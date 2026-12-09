// Demo: kệ băng mixtape. Tường dán dữ liệu nghe thật (ở đây là dữ liệu mẫu cùng dạng playback_events),
// kệ chứa các cuộn bạn bè gửi, chọn một cuộn thì nhìn xuống bàn để nghe; lời nhắn nằm trên bìa gấp (J-card).
// Chạy độc lập, chưa gắn vào app:  quickshell -p .impeccable/demo/mixtape/MixtapeDemo.qml
// Chụp một trạng thái:  NUTSTY_DEMO_STATE=shelf|front|short|medium|long|pinned|end|hover|box|returned NUTSTY_DEMO_SHOT=/đường/dẫn.png
// Bàn thu băng tặng bạn:  NUTSTY_DEMO_STATE=record|recordfull|recpick|recsong|recletter|recpin|recfriends|recsent|recwrite (hoặc nút "Thu băng tặng bạn" trong bảng thử)
// Dữ liệu tường:        NUTSTY_DEMO_DATA=full|some|none (none = người mới, tường và kệ trống)
// Cảnh tường, kệ, bàn và cuộn băng là ảnh render Blender (render_assets.py -> render/, toạ độ ở render/layout.js);
// chữ, bìa nhạc và chuyển động ghép đè bằng QML để đổi được tiếng Việt / tiếng Anh.
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Window
import Quickshell
import "render/layout.js" as LJ
import "handwrite.js" as HW

ShellRoot {
    FloatingWindow {
        id: win
        implicitWidth: 1000
        implicitHeight: 780
        color: "#0c0805"
        title: "Mixtape demo"

        // ---- giả lập accentColor và I18n.tr của app ----
        property color accentColor: "#deb06c"
        property string locale: "vi"
        function tr(vi, en) { return locale === "vi" ? vi : en; }
        property bool lite: false
        property bool panelOpen: false

        readonly property color ink: "#22306a"          // mực bút bi xanh
        readonly property color inkSoft: Qt.rgba(0.13, 0.19, 0.42, 0.78)
        readonly property color pencil: "#2b2219"
        readonly property color paper: "#f1e8d4"
        readonly property color paperBack: "#ddd0b4"
        readonly property color rust: "#b4643a"
        readonly property color text1: Qt.rgba(1, 0.97, 0.92, 0.94)
        readonly property color text2: Qt.rgba(1, 0.93, 0.84, 0.7)
        function accentA(a) { return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, a); }

        FontLoader { id: hand; source: "BadScript-Regular.ttf" }
        FontLoader { id: serif; source: "InstrumentSerif-Regular.ttf" }
        readonly property string handFont: hand.status === FontLoader.Ready ? hand.name : "Bad Script"
        readonly property string serifFont: serif.status === FontLoader.Ready ? serif.name : "Instrument Serif"

        // ---- dữ liệu tường: mẫu, cùng dạng với get_period_stats() trong backend/database.py ----
        // mỗi mảng giấy trên tường chỉ hiện khi có dữ liệu của nó; người mới chưa nghe gì thì tường trống trơn
        property string dataSet: "full"           // full | some | none (bảng thử đổi qua lại)
        property var topSongs: []
        property var newFinds: []
        property var favArtist: null
        property var favAlbum: null
        property var lyricLines: []
        property var monthTotal: null
        readonly property var sampleTop: [
            { title: "Mưa Đầu Ngõ", artist: "Gió Bấc", plays: 42, cover: "cover_1.png" },
            { title: "Đèn Đường Vàng", artist: "Hạ Vy", plays: 31, cover: "cover_3.png" },
            { title: "Ga Cuối", artist: "Tổ Khúc Đêm", plays: 27, cover: "cover_2.png" }
        ]
        readonly property var sampleNew: [
            { title: "Sân Thượng", artist: "Mây Lửng", cover: "cover_4.png" },
            { title: "Thư Chưa Gửi", artist: "Hạ Vy", cover: "cover_6.png" }
        ]
        readonly property var sampleLyrics: [
            { vi: "đèn đường vàng như đợi ai về muộn", en: "the streetlight waits for someone coming home late", song: "Đèn Đường Vàng" },
            { vi: "mưa đầu ngõ, ướt cả câu chưa nói", en: "rain at the lane's end soaks the words unsaid", song: "Mưa Đầu Ngõ" }
        ]
        // daysLeft: số ngày còn lại để nghe cuộn còn bọc màng; quá hạn thì băng tự gửi trả người gửi
        readonly property var sampleTapes: [
            { titleVi: "Băng cho Hiếu", titleEn: "A tape for Hieu", sender: "Shiraori", band: "#deb06c", isNew: true, daysLeft: 9, art: 0 },
            { titleVi: "nhạc chạy deadline", titleEn: "deadline fuel", sender: "Minh Anh", band: "#86a6c8", isNew: true, daysLeft: 2, art: 1 },
            { titleVi: "mưa tháng sáu", titleEn: "june rain", sender: "Khoa", band: "#c98a7f", isNew: false, daysLeft: 0, art: 2 },
            { titleVi: "đi Đà Lạt", titleEn: "road to Da Lat", sender: "Shiraori", band: "#9fb98a", isNew: false, daysLeft: 0, art: 3 },
            { titleVi: "nghe lúc mất ngủ", titleEn: "for sleepless nights", sender: "Vy", band: "#b49ac9", isNew: false, daysLeft: 0, art: 4 },
            { titleVi: "hè 2025", titleEn: "summer 2025", sender: "Khoa", band: "#e0a15a", isNew: false, daysLeft: 0, art: 5 },
            { titleVi: "bài tụi mình hát", titleEn: "songs we sang", sender: "Minh Anh", band: "#d07b6a", isNew: false, daysLeft: 0, art: 6 }
        ]
        // kệ chỉ đứng được 7 cuộn; cuộn cũ hơn nằm trong hộp giày cuối kệ
        readonly property var sampleBox: [
            { titleVi: "ôn thi cuối kỳ", titleEn: "finals week", sender: "Vy", band: "#c9b07a", isNew: false, daysLeft: 0, art: 7 },
            { titleVi: "Tết ở quê", titleEn: "Tet back home", sender: "Khoa", band: "#c97a6a", isNew: false, daysLeft: 0, art: 8 },
            { titleVi: "nhạc pha cà phê", titleEn: "coffee brewing", sender: "Shiraori", band: "#9a8a72", isNew: false, daysLeft: 0, art: 9 },
            { titleVi: "đạp xe đêm", titleEn: "night cycling", sender: "Minh Anh", band: "#7a9ab0", isNew: false, daysLeft: 0, art: 10 },
            { titleVi: "mùa thi 2024", titleEn: "exam season 2024", sender: "Vy", band: "#b0907a", isNew: false, daysLeft: 0, art: 11 }
        ]
        property var boxTapes: []
        property bool boxOpen: false
        readonly property int shelfMax: 7
        property int emptyMsgIdx: 0

        function loadData(set) {
            dataSet = set;
            if (set === "none") emptyMsgIdx = Math.floor(Math.random() * 3);
            var full = set === "full", some = set === "some";
            topSongs = full ? sampleTop : (some ? sampleTop.slice(0, 1) : []);
            newFinds = full ? sampleNew : (some ? sampleNew.slice(0, 1) : []);
            favArtist = full || some ? ({ name: "Hạ Vy", plays: 128 }) : null;
            favAlbum = full ? ({ title: "Những Chiều Không Tên", artist: "Gió Bấc", cover: "album.png" }) : null;
            lyricLines = full ? sampleLyrics : (some ? sampleLyrics.slice(0, 1) : []);
            monthTotal = full ? ({ minutes: 1240, songs: 86 }) : (some ? ({ minutes: 95, songs: 12 }) : null);
            shelf.clear();
            var n = full ? sampleTapes.length : (some ? 2 : 0);
            for (var i = 0; i < n; i++) {
                var t = Object.assign({}, sampleTapes[i]);
                t.returned = false;
                shelf.append(t);
            }
            boxTapes = full ? sampleBox.slice() : [];
            boxOpen = false; hoverIdx = -1; flyIdx = -1; fly = 0; tapeIdx = 0; boxPick = -1; cardAway = false;
            if (mode !== "shelf") { mode = "shelf"; playing = false; reading = false; }
        }
        // mảng giấy nào trên tường có dữ liệu
        function groupOn(g) {
            if (g.indexOf("top") === 0 && g !== "capTop") return topSongs.length > Number(g.slice(3));
            if (g === "capTop") return topSongs.length > 0;
            if (g === "album") return favAlbum !== null;
            if (g === "artist") return favArtist !== null;
            if (g.indexOf("lyric") === 0) return lyricLines.length > Number(g.slice(5));
            if (g.indexOf("new") === 0) return newFinds.length > Number(g.slice(3));
            if (g === "capNew") return newFinds.length > 0;
            if (g === "month") return monthTotal !== null;
            if (g === "capShelf") return true;      // nhãn kệ của chính mình, luôn dán
            return false;
        }
        // hộp còn màng để lâu (còn <= 3 ngày) thì màng ngả vàng, bám bụi
        function caseKind(i) {
            if (i < 0 || i >= shelf.count) return "";
            var t = shelf.get(i);
            if (!t.isNew) return "";
            return t.daysLeft <= 3 && lay.wall.cases[i].new ? "o" : "w";
        }
        // shelf.get() không báo đổi cho binding: tăng số này mỗi khi kệ thay đổi để các phép đếm tính lại
        property int shelfRev: 0
        ListModel { id: shelf }
        Connections {
            target: shelf
            function onDataChanged() { win.shelfRev++; }
            function onRowsInserted() { win.shelfRev++; }
            function onRowsRemoved() { win.shelfRev++; }
            function onModelReset() { win.shelfRev++; }
        }
        property int tapeIdx: 0
        // cuộn rút từ hộp giày ra nghe thẳng, kệ giữ nguyên (-1: đang nghe cuộn trên kệ)
        property int boxPick: -1
        readonly property var curTape: boxPick >= 0 && boxPick < boxTapes.length ? boxTapes[boxPick]
                                       : (shelfRev >= 0 && shelf.count ? shelf.get(Math.min(tapeIdx, shelf.count - 1)) : null)
        // ảnh hộp, băng, J-card: cuộn trong hộp mượn ảnh của ô có màu gần nhất
        // mỗi cuộn có ảnh riêng (gáy, nhãn, J-card): art 0..6 cuộn kệ mẫu, 7..11 cuộn hộp giày mẫu
        readonly property int artIdx: curTape ? curTape.art : 0
        readonly property string tapeTitle: curTape ? (locale === "vi" ? curTape.titleVi : curTape.titleEn) : ""
        readonly property string sender: curTape ? curTape.sender : ""
        readonly property color tapeBand: curTape ? curTape.band : accentColor
        readonly property int newCount: {
            var n = shelfRev * 0;
            for (var i = 0; i < shelf.count; i++) if (shelf.get(i).isNew && !shelf.get(i).returned) n++;
            return n;
        }
        // cuộn còn màng sắp hết hạn gần nhất (-1 nếu không có)
        readonly property int expiringIdx: {
            var best = -1 + shelfRev * 0;
            for (var i = 0; i < shelf.count; i++) {
                var t = shelf.get(i);
                if (t.isNew && !t.returned && t.daysLeft <= 3 && (best < 0 || t.daysLeft < shelf.get(best).daysLeft)) best = i;
            }
            return best;
        }
        // số cuộn còn màng sắp hết hạn (<= 3 ngày) và danh sách bạn gửi cuộn mới (không trùng tên)
        readonly property int expiringCount: {
            var k = shelfRev * 0;
            for (var i = 0; i < shelf.count; i++) {
                var t = shelf.get(i);
                if (t.isNew && !t.returned && t.daysLeft <= 3) k++;
            }
            return k;
        }
        readonly property var newSenders: {
            shelfRev;
            var out = [];
            for (var i = 0; i < shelf.count; i++) {
                var t = shelf.get(i);
                if (t.isNew && !t.returned && out.indexOf(t.sender) < 0) out.push(t.sender);
            }
            return out;
        }
        // hết hạn mà chưa bóc: băng rời kệ về lại người gửi, chỗ trống còn mẩu phiếu
        function expire(i) {
            if (i < 0) return;
            shelf.setProperty(i, "daysLeft", 0);
            shelf.setProperty(i, "returned", true);
        }
        // cất mẩu phiếu đi: dồn kệ, lấy cuộn mới nhất trong hộp giày ra đứng cuối kệ
        function clearSlip(i) {
            shelf.remove(i);
            if (boxTapes.length > 0 && shelf.count < shelfMax) {
                var b = boxTapes.slice();
                var t = b.shift();
                t.returned = false;
                shelf.append(t);
                boxTapes = b;
            }
        }
        // ---- kéo thả: sắp xếp kệ, lôi cuộn trong hộp giày lên kệ (đổi chỗ), cất cuộn trên kệ vào hộp ----
        property string dragKind: ""        // "" | "shelf" | "box"
        property int dragIdx: -1            // ô đang kéo (shelf) hoặc dòng trong hộp (box)
        property real dragX: 0              // chuột, toạ độ wallView
        property real dragY: 0
        property int dropSlot: -1           // ô dưới chuột; = shelf.count nghĩa là ô trống cuối kệ
        property bool dropBox: false        // chuột đang trên hộp giày
        property bool dragEnded: false      // nuốt cú click ngay sau khi thả
        property bool cardAway: false       // thẻ hộp giày đã cất sau khi kéo một cuộn ra
        readonly property var dragTape: dragKind === "box" ? boxTapes[dragIdx]
                                        : (dragKind === "shelf" && shelfRev >= 0 && dragIdx >= 0 && dragIdx < shelf.count ? shelf.get(dragIdx) : null)
        // cuộn còn màng và phiếu gửi trả đứng yên đầu kệ; chỉ cuộn đã nghe mới sắp xếp, cất hộp được
        function movable(j) {
            if (j < 0 || j >= shelf.count) return false;
            var t = shelf.get(j);
            return !t.isNew && !t.returned;
        }
        function tapeAt(j) {
            var t = shelf.get(j);
            return { titleVi: t.titleVi, titleEn: t.titleEn, sender: t.sender, band: t.band, isNew: t.isNew,
                     daysLeft: t.daysLeft, art: t.art, returned: t.returned };
        }
        function slotAt(x, y) {
            var cs = lay.wall.cases, best = -1, bd = 1e9;
            for (var j = 0; j < shelfMax; j++) {
                var c = cs[j];
                if (y < c.cut[1] - 70 || y > c.cut[1] + c.cut[3] + 40) continue;
                var d = Math.abs(x - (c.cut[0] + c.cut[2] / 2));
                if (d < bd && d < lay.wall.colW) { bd = d; best = j; }
            }
            return best;
        }
        function overBox(x, y) {
            var r = lay.wall.shoe.body;
            return x >= r[0] && x <= r[0] + r[2] && y >= r[1] - 60 && y <= r[1] + r[3];
        }
        function startDrag(kind, idx, x, y) {
            dragKind = kind; dragIdx = idx; hoverIdx = -1;
            if (kind === "box") cardAway = true;
            // nhấc lên: bóng đổ tách khỏi chân hộp, xa và mờ dần ra theo độ cao chứ không bật ra cái rụp
            settleAnim.stop(); liftAnim.from = lift; liftAnim.to = 1; liftAnim.restart();
            dragMove(x, y);
        }
        function dragMove(x, y) {
            dragX = x; dragY = y;
            var j = slotAt(x, y);
            if (dragKind === "shelf") {
                dropBox = overBox(x, y);
                // kéo qua ô nào thì dời luôn: các hộp khác dạt sang nhường chỗ
                if (!dropBox && movable(j) && j !== dragIdx) {
                    var m = j < dragIdx ? shiftOf(dragIdx - 1, j, -1) : shiftOf(dragIdx + 1, j, 1);
                    shelf.move(dragIdx, j, 1); dragIdx = j;
                    shelfShifted(m);
                }
                dropSlot = dropBox ? -1 : j;
            } else if (dragKind === "box") {
                if (j >= shelf.count) j = shelf.count < shelfMax ? shelf.count : -1;
                dropSlot = j;
                hoverIdx = movable(j) ? j : -1;      // hộp sắp bị đổi rút ra một chút
            }
        }
        function endDrag() {
            var mouth = boxMouth();
            if (dragKind === "shelf" && dropBox && movable(dragIdx)) {
                var t = tapeAt(dragIdx);
                settleTo(t, dragIdx, -1, mouth[0], mouth[1], true);
                var m = dragIdx + 1 < shelf.count ? shiftOf(dragIdx + 1, shelf.count - 1, 1) : {};
                shelf.remove(dragIdx);
                boxTapes = [t].concat(boxTapes);
                shelfShifted(m);                 // các hộp bên phải dồn sang lấp chỗ trống
            } else if (dragKind === "shelf" && dragIdx >= 0) {
                settleTo(tapeAt(dragIdx), dragIdx, dragIdx, slotCx(dragIdx), lay.wall.cases[dragIdx].cut[1] + lay.wall.cases[dragIdx].cut[3] * 0.42, false);
            } else if (dragKind === "box" && dragIdx >= 0 && dragIdx < boxTapes.length) {
                var b = boxTapes.slice(), n = b.splice(dragIdx, 1)[0], j = dropSlot;
                n = Object.assign({}, n, { returned: false });
                if (j >= 0 && j === shelf.count && j < shelfMax) {
                    shelf.append(n); boxTapes = b;
                    settleTo(n, j, j, slotCx(j), lay.wall.cases[j].cut[1] + lay.wall.cases[j].cut[3] * 0.42, false);
                } else if (movable(j)) {
                    var old = tapeAt(j);
                    b.unshift(old); shelf.set(j, n); boxTapes = b;
                    settleTo(n, j, j, slotCx(j), lay.wall.cases[j].cut[1] + lay.wall.cases[j].cut[3] * 0.42, false);
                    leaveTape = old; leaveSlot = j; leaveAnim.restart();
                } else {
                    settleTo(n, 2, -1, mouth[0], mouth[1], true);     // thả ra ngoài: cuộn về lại hộp
                }
                boxOpen = false;
            }
            dragKind = ""; dragIdx = -1; dropSlot = -1; dropBox = false; hoverIdx = -1;
            dragEnded = true;
        }
        // ---- chuyển động kéo thả: hộp là vật thật trên kệ, không nhảy ô ----
        // hộp bị dạt: trượt ngang dọc mặt kệ từ chỗ cũ tới ô mới (ảnh cắt rời, xong thì về ảnh render của ô)
        signal shelfShifted(var moves)          // { art: độ lệch px so với ô mới }
        readonly property int slideMs: lite ? 0 : 240
        function slotCx(k) { var c = lay.wall.cases[k]; return c.cut[0] + c.cut[2] / 2; }
        function shiftOf(from, to, d) {         // các hộp từ ô from tới ô to, mỗi hộp dời một ô theo chiều -d
            var m = {};
            for (var k = from; k !== to + d; k += d) m[shelf.get(k).art] = slotCx(k) - slotCx(k - d);
            return m;
        }
        function sliding(i) { var it = slideRep.count > i ? slideRep.itemAt(i) : null; return it !== null && it.sliding; }
        // hộp đang cầm khi thả: đáp xuống đúng ô, hoặc chui vào miệng hộp giày
        property bool settling: false
        property int settleIdx: -1              // ô chờ hộp đáp xuống (giữ trống đến lúc chạm)
        property int settleSlot: 2              // ô lấy hình dạng ảnh cắt
        property var settleTape: null
        property real gX: 0
        property real gY: 0
        property real gRot: -3
        property real gScale: 1.06
        property real gOp: 1
        // độ nhấc của hộp đang cầm: 1 = bóng đổ xa dưới tay, 0 = bóng nằm sát chân như lúc đứng trên kệ
        property real lift: 0
        property bool settleBox: false
        NumberAnimation { id: liftAnim; target: win; property: "lift"; duration: win.lite ? 0 : 160; easing.type: Easing.OutCubic }
        function settleTo(tape, geomSlot, idx, tx, ty, intoBox) {
            settleAnim.stop();
            gX = dragX; gY = dragY; gRot = dropBox ? 8 : -3; gScale = 1.06; gOp = 1;
            settleTape = tape; settleSlot = geomSlot; settleIdx = idx; settling = true; settleBox = intoBox;
            liftAnim.stop(); sL.from = lift;
            sX.to = tx; sY.to = ty; sR.to = intoBox ? 4 : 0; sS.to = intoBox ? 0.86 : 1; sO.to = intoBox ? 0 : 1;
            sX.duration = sY.duration = sR.duration = sS.duration = lite ? 0 : (intoBox ? 300 : 230);
            sO.duration = lite ? 0 : 300;
            sL.duration = sX.duration;
            settleAnim.start();
        }
        function boxMouth() { return [shoeBox.midX, shoeBox.rimY0 + 40]; }
        ParallelAnimation {
            id: settleAnim
            NumberAnimation { id: sX; target: win; property: "gX"; easing.type: Easing.OutCubic }
            NumberAnimation { id: sY; target: win; property: "gY"; easing.type: Easing.OutCubic }
            NumberAnimation { id: sR; target: win; property: "gRot"; easing.type: Easing.OutCubic }
            NumberAnimation { id: sS; target: win; property: "gScale"; easing.type: Easing.OutCubic }
            NumberAnimation { id: sO; target: win; property: "gOp"; easing.type: Easing.InQuad }
            NumberAnimation { id: sL; target: win; property: "lift"; to: 0; easing.type: Easing.InOutQuad }
            onFinished: { win.settling = false; win.settleIdx = -1; win.settleTape = null; }
        }
        // cuộn bị đổi chỗ rời kệ: nhích ra, bay vòng một đường cong rồi rơi vào hộp giày
        property var leaveTape: null
        property int leaveSlot: 0
        property real leaveP: 0
        NumberAnimation { id: leaveAnim; target: win; property: "leaveP"; from: 0; to: 1; duration: win.lite ? 0 : 520
                          easing.type: Easing.InOutCubic; onFinished: win.leaveTape = null }
        readonly property string dragHint: {
            if (dragKind === "shelf") return dropBox ? tr("cất vào hộp giày", "put it in the shoe box") : "";
            if (dragKind !== "box") return "";
            var j = dropSlot;
            if (j < 0) return tr("thả ra ngoài thì cuộn về lại hộp", "let go to put it back");
            if (j === shelf.count) return tr("đặt vào ô trống", "into the empty slot");
            if (!movable(j)) return tr("cuộn mới nằm yên đầu kệ", "new tapes stay up front");
            var t = shelf.get(j);
            return tr("đổi chỗ với ", "swap with ") + (locale === "vi" ? t.titleVi : t.titleEn);
        }
        // rút một cuộn trong hộp giày ra nghe: bay thẳng từ hộp xuống bàn, kệ giữ nguyên; nghe xong về lại hộp
        function takeFromBox(j) {
            boxOpen = false;
            boxPick = j;
            trackIdx = 0; pos = 0; finished = false; reading = false; noteKey = "";
            flyIdx = shelfMax + j; hoverIdx = -1;     // không trùng ô nào trên kệ
            mode = "listen";
            playing = false;
            flyAnim.stop(); flyAnim.from = fly; flyAnim.to = 1; flyAnim.duration = lite ? 0 : 1150; flyAnim.start();
        }

        // ---- nội dung cuộn đang nghe (giả) ----
        // một cuộn băng 5 đến 10 bài (dưới 5 thì không gửi được, đủ 10 thì không thêm được)
        readonly property var tracks: [
            { title: "Mưa Đầu Ngõ", artist: "Gió Bấc", dur: 24 },
            { title: "Trà Sữa Lúc Mười Giờ", artist: "Tổ Khúc Đêm", dur: 20 },
            { title: "Đèn Đường Vàng", artist: "Hạ Vy", dur: 22 },
            { title: "Xe Buýt Số Chín", artist: "Lam Chiều", dur: 18 },
            { title: "Gác Trọ Có Mèo", artist: "Gió Bấc", dur: 21 },
            { title: "Ngã Tư Kẹt Xe", artist: "Nhóm Mái Tôn", dur: 19 },
            { title: "Hè Năm Lớp Chín", artist: "Hạ Vy", dur: 23 },
            { title: "Ngủ Ngon Nha", artist: "Tổ Khúc Đêm", dur: 20 }
        ]
        readonly property var notesVi: ({
            short: "Bài này để dành nghe lúc trời mưa nha.",
            medium: "Bài vừa rồi là bài tụi mình nghe hoài hồi ôn thi đó. Mỗi lần nghe lại là nhớ cái bàn gỗ cạnh cửa sổ thư viện, nhớ ly trà sữa bị đá tan hết vì hai đứa mải cãi nhau một câu hỏi. Bài tiếp theo thì mới hơn, nghe thử coi có hợp không.",
            long: "Hiếu ơi, thật ra mình làm cuộn băng này từ tuần trước rồi mà cứ chần chừ mãi không gửi. Mấy bài trong đây toàn là bài mình nghe trên đường đi làm, lúc kẹt xe ở ngã tư, lúc trời mưa không chịu tạnh, lúc tự nhiên thấy nhớ hồi tụi mình còn ngồi chung một dãy bàn. Bài đầu tiên là bài cậu gửi cho mình đầu tiên đó, chắc cậu quên rồi, nhưng mình thì nhớ, vì hôm đó mình đang buồn mà nghe xong tự nhiên thấy nhẹ hơn hẳn. Bài thứ hai mình mới tìm được, nghe đoạn điệp khúc là biết ngay cậu sẽ thích, vì nó y như kiểu nhạc cậu hay bật lúc dọn phòng. Bài cuối cùng thì để cậu tự đoán vì sao mình chọn. Không cần nghe một lần cho hết đâu, cứ để dành lúc nào rảnh, pha một ly gì đó ấm ấm rồi ngồi nghe từ từ. Nghe xong thì nhắn cho mình một câu thôi cũng được, kiểu bài nào hay nhất, bài nào dở nhất. Mình chờ đó nha. Cảm ơn cậu vì đã luôn ở đó, kể cả mấy lúc mình khó chịu nhất."
        })
        readonly property var notesEn: ({
            short: "Save this one for a rainy evening.",
            medium: "That last song is the one we played on repeat during exam week. Every time I hear it I remember the wooden desk by the library window, and the milk tea that went watery because we were too busy arguing about one question. The next one is newer, tell me if it fits.",
            long: "Hey, I actually made this tape last week and kept putting off sending it. Every song in here is something I listened to on the way to work, stuck at the crossroads, waiting out rain that would not stop, suddenly missing the days we shared a row of desks. The first song is the very first one you ever sent me. You have probably forgotten, but I have not, because I was having a bad day and it made everything feel lighter. The second one I only found recently, and one listen to the chorus told me you would love it, because it sounds exactly like what you play while cleaning your room. The last one you will have to guess why I picked it. No need to hear it all in one go. Save it for a free evening, make something warm to drink and take your time. When you are done, send me one line, which song was best and which was worst. I will be waiting. Thank you for always being there, even when I was at my most difficult."
        })
        property var noteAfter: ({ 1: "medium", 4: "long" })
        readonly property var pinned: ({ track: 0, at: 9, vi: "nghe đoạn này nè, mình nổi da gà luôn", en: "listen to this part, it gives me chills" })

        // ---- trạng thái ----
        readonly property var lay: LJ.L
        readonly property var deskBody: lay.desk.body   // tâm thân băng trên bàn (px logic)
        // hộp mở và J-card hiện dần khi cuộn băng vừa chạm bàn
        readonly property real deskIn: Math.max(0, Math.min(1, (fly - 0.55) / 0.45))
        property string mode: "shelf"          // shelf | listen
        property int flyIdx: -1                 // cuộn đang rời kệ (-1: tất cả nằm trên kệ)
        property int hoverIdx: -1
        readonly property int tipFrames: 6       // số khung hộp ngả render sẵn (TIP_FRAMES trong render_assets.py)
        property real fly: 0                    // 0 = trong ô kệ, 1 = nằm trên bàn
        property real hubAngle: 0
        // hai trục quay ngược chiều kim đồng hồ khi chạy mặt A. Băng chạy qua đầu từ với tốc độ dài cố định,
        // nên trục nào khối băng nhỏ thì quay nhanh hơn (góc/giây = tốc độ / bán kính)
        property real hubAngleL: 0
        property real hubAngleR: 0
        // bán kính khối băng (cm): cuộn trái vơi dần, cuộn phải đầy dần, tổng diện tích băng không đổi
        // khung cửa sổ chỉ lộ mép trong của hai khối, nên khoảng hở giữa chúng trượt dần sang trái (~1 cm cả cuộn)
        readonly property real packMaxCm: 2.3
        readonly property real packMinCm: 1.15
        property real demoSpeed: 1              // nút demo: tua nhanh để thấy khối băng chuyển cuộn
        readonly property real packL: Math.sqrt(packMaxCm * packMaxCm - progress * (packMaxCm * packMaxCm - packMinCm * packMinCm))
        readonly property real packR: Math.sqrt(packMinCm * packMinCm + progress * (packMaxCm * packMaxCm - packMinCm * packMinCm))
        property int trackIdx: 0
        property real pos: 0
        property bool playing: false
        property bool reading: false
        property bool finished: false
        property string noteKey: ""
        // đã nghe xong (hoặc cuộn đã bóc màng từ trước) thì được bấm bài & kéo vạch chì tua thoải mái
        readonly property bool canSeek: (shelfRev >= 0 && curTape ? !curTape.isNew : false) || finished
        function seekTrack(idx, sec) {
            if (!canSeek || idx < 0 || idx >= tracks.length) return;
            trackIdx = idx;
            pos = Math.max(0, Math.min(tracks[idx].dur - 0.1, sec || 0));
            finished = false;
            reading = false;
            noteKey = "";
            playing = true;
        }
        readonly property real totalDur: tracks.reduce((a, t) => a + t.dur, 0)
        readonly property real elapsed: {
            var s = 0;
            for (var i = 0; i < trackIdx; i++) s += tracks[i].dur;
            return Math.min(totalDur, s + pos);
        }
        readonly property real progress: totalDur > 0 ? elapsed / totalDur : 0
        readonly property string noteText: noteKey === "" ? "" : (locale === "vi" ? notesVi : notesEn)[noteKey]
        readonly property bool showPinned: mode === "listen" && playing && !reading && trackIdx === pinned.track && pos >= pinned.at && pos < pinned.at + 7

        function fmt(s) {
            s = Math.max(0, Math.floor(s));
            var m = Math.floor(s / 60), r = s % 60;
            return m + ":" + (r < 10 ? "0" : "") + r;
        }
        function openTape(i) {
            tapeIdx = i; boxPick = -1;
            trackIdx = 0; pos = 0; finished = false; reading = false; noteKey = "";
            flyIdx = i; hoverIdx = -1;
            mode = "listen";
            playing = false;
            flyAnim.stop(); flyAnim.from = fly; flyAnim.to = 1; flyAnim.duration = lite ? 0 : 1150; flyAnim.start();
        }
        function backToShelf() {
            playing = false; reading = false; mode = "shelf";
            flyAnim.stop(); flyAnim.from = fly; flyAnim.to = 0; flyAnim.duration = lite ? 0 : 1000; flyAnim.start();
        }
        NumberAnimation {
            id: flyAnim
            target: win; property: "fly"
            easing.type: Easing.Linear
            onFinished: {
                if (win.fly <= 0) { win.flyIdx = -1; win.boxPick = -1; }
                else if (!win.finished && !win.reading) win.playing = true;   // đặt xuống bàn rồi mới chạy
            }
        }
        FrameAnimation {
            running: win.playing && !win.reading && !win.lite && win.mode === "listen"
            onTriggered: {
                win.hubAngle = (win.hubAngle + frameTime * 140) % 360;
                win.hubAngleL = (win.hubAngleL - frameTime * win.demoSpeed * 238 / win.packL) % 360;
                win.hubAngleR = (win.hubAngleR - frameTime * win.demoSpeed * 238 / win.packR) % 360;
            }
        }
        function endOfTrack() {
            var key = noteAfter[trackIdx];
            if (key !== undefined) { noteKey = key; reading = true; return; }
            advance();
        }
        function advance() {
            if (trackIdx + 1 >= tracks.length) {
                pos = tracks[trackIdx].dur; playing = false; finished = true;
                if (boxPick < 0) shelf.setProperty(tapeIdx, "isNew", false);   // nghe hết: bóc màng, lên kệ
                return;
            }
            trackIdx += 1; pos = 0;
        }
        function continueAfterNote() { reading = false; advance(); }
        function demoNote(key) { if (mode !== "listen") openTape(tapeIdx); noteKey = key; reading = true; }
        function restart() { if (boxPick >= 0) takeFromBox(boxPick); else openTape(tapeIdx); }

        // ================= THU BĂNG TẶNG BẠN (phía người gửi) =================
        // bàn thu: băng trắng Nutsty, bìa trắng mở phẳng (chép bố cục bìa thật), bút bi, tập giấy note.
        // Cuộn đang làm dở giữ nguyên khi rời bàn (app thật: lưu xuống đĩa), quay lại làm tiếp.
        readonly property var rec: lay.record
        // thư viện mẫu; yt: false = bài trong máy chưa khớp được bản trên YouTube Music, bạn không nghe được
        readonly property var sampleLib: [
            { title: "Mưa Đầu Ngõ", artist: "Gió Bấc", dur: 232, yt: true },
            { title: "Trà Sữa Lúc Mười Giờ", artist: "Tổ Khúc Đêm", dur: 198, yt: true },
            { title: "Đèn Đường Vàng", artist: "Hạ Vy", dur: 245, yt: true },
            { title: "Xe Buýt Số Chín", artist: "Lam Chiều", dur: 207, yt: true },
            { title: "Gác Trọ Có Mèo", artist: "Gió Bấc", dur: 221, yt: true },
            { title: "Ngã Tư Kẹt Xe", artist: "Nhóm Mái Tôn", dur: 178, yt: true },
            { title: "Hè Năm Lớp Chín", artist: "Hạ Vy", dur: 261, yt: true },
            { title: "Ngủ Ngon Nha", artist: "Tổ Khúc Đêm", dur: 189, yt: true },
            { title: "Sân Thượng", artist: "Mây Lửng", dur: 216, yt: true },
            { title: "Thư Chưa Gửi", artist: "Hạ Vy", dur: 252, yt: true },
            { title: "Ga Cuối", artist: "Tổ Khúc Đêm", dur: 302, yt: true },
            { title: "Chiều Chủ Nhật", artist: "Lam Chiều", dur: 224, yt: true },
            { title: "Bản Thu Ở Phòng Tập", artist: "Nhóm Mái Tôn", dur: 196, yt: false },
            { title: "Phố Không Đèn", artist: "Mây Lửng", dur: 235, yt: true },
            { title: "Ly Cà Phê Thứ Hai", artist: "Gió Bấc", dur: 200, yt: true },
            { title: "Đường Về Nhà", artist: "Hạ Vy", dur: 270, yt: true }
        ]
        readonly property var friends: ["Shiraori", "Minh Anh", "Khoa", "Vy"]
        readonly property int recMin: 5
        readonly property int recMax: 10
        readonly property int sideSec: 30 * 60          // băng C60: mỗi mặt 30 phút
        ListModel { id: recList }                       // title, artist, dur, yt, lib, letter, pinAt, pinText
        property int recRev: 0                          // tăng khi danh sách đổi, để các binding tính lại
        property string recName: ""
        property var recTo: ["Shiraori"]                // một người nhận mặc định, chọn 1 hoặc nhiều bạn
        property bool recMulti: false                   // false: tặng 1 bạn | true: tặng nhiều bạn cùng lúc
        property string recFriendQuery: ""              // lọc nhanh tên bạn trong tờ người nhận
        readonly property var recFilteredFriends: {
            var q = recFriendQuery.trim().toLowerCase();
            if (q === "") return friends;
            var out = [];
            for (var i = 0; i < friends.length; i++)
                if (friends[i].toLowerCase().indexOf(q) >= 0) out.push(friends[i]);
            return out;
        }
        function setRecMulti(multi) {
            recMulti = multi;
            if (!multi && recTo.length > 1) recTo = [recTo[0]];
        }
        function pickFriend(name) {
            if (!recMulti) {
                recTo = [name];
                return;
            }
            var t = recTo.slice(), k = t.indexOf(name);
            if (k >= 0) t.splice(k, 1); else t.push(name);
            recTo = t;
        }
        property string recPanel: ""                    // "" | picker | song | letter | pin | friends
        property int recSel: -1                         // bài đang mở phiếu
        property int recInkIdx: -1                      // bài bút đang viết
        property real recInk: 1                         // 0..1 nét chữ đã viết ra
        property real recInkW: 120
        property bool recShown: false
        property string recSent: ""                     // "" | sending | sent
        property string recQuery: ""

        function effDur(t) {
            if (!t) return 0;
            var st = t.clipStart || 0;
            var en = (t.clipEnd !== undefined && t.clipEnd > 0) ? t.clipEnd : t.dur;
            return Math.max(1, en - st);
        }
        function isTrimmed(t) {
            if (!t) return false;
            var st = t.clipStart || 0;
            var en = (t.clipEnd !== undefined && t.clipEnd > 0) ? t.clipEnd : t.dur;
            return st > 0 || en < t.dur;
        }
        // xếp bài lên hai mặt như thu thật: tính theo thời lượng thật (có cắt đoạn), hết 30 phút mặt A thì sang mặt B
        readonly property var recSides: {
            recRev;
            var out = [], a = 0, b = 0, ra = 0, rb = 0;
            for (var i = 0; i < recList.count; i++) {
                var d = effDur(recList.get(i));
                if (rb === 0 && a + d <= sideSec) { out.push({ side: 0, row: ra++ }); a += d; }
                else { out.push({ side: 1, row: rb++ }); b += d; }
            }
            return { list: out, a: a, b: b, ra: ra, rb: rb };
        }
        // chỗ cho bài kế: dòng trống đầu tiên của mặt đang thu
        readonly property var recNext: recSides.rb === 0 ? { side: 0, row: recSides.ra } : { side: 1, row: recSides.rb }
        function recFits(d) {
            var s = recSides;
            if (recList.count >= recMax) return false;
            return (s.rb === 0 && s.a + d <= sideSec) || s.b + d <= sideSec;
        }
        function recHas(lib) {
            recRev;
            for (var i = 0; i < recList.count; i++) if (recList.get(i).lib === lib) return true;
            return false;
        }
        readonly property int recUnmatched: {
            recRev;
            var k = 0;
            for (var i = 0; i < recList.count; i++) if (!recList.get(i).yt) k++;
            return k;
        }
        readonly property bool recHasNotes: {
            recRev;
            for (var i = 0; i < recList.count; i++) {
                var t = recList.get(i);
                if (t.letter !== "" || t.pinAt >= 0 || isTrimmed(t)) return true;
            }
            return false;
        }
        property int recHoverRow: -1
        property string recHoverAct: ""                 // "" | "row" | "clip" | "letter" | "pin" | "del"
        readonly property string recToText: recTo.join(", ")
        readonly property string recTitle: {
            if (recName.trim() !== "") return recName.trim();
            if (recTo.length === 0) return tr("Cuộn băng mới", "New mixtape");
            if (recTo.length === 1) return tr("Băng cho ", "A tape for ") + recTo[0];
            if (recTo.length === friends.length) return tr("Băng cho cả nhóm", "A tape for everyone");
            return tr("Băng cho " + recTo[0] + " & " + (recTo.length - 1) + " bạn khác",
                      "A tape for " + recTo[0] + " & " + (recTo.length - 1) + (recTo.length === 2 ? " other" : " others"));
        }
        // lý do chưa gửi được, theo thứ tự cần làm; rỗng = gửi được
        readonly property string recBlock: recList.count < recMin
            ? tr("cần ít nhất " + recMin + " bài, còn thiếu " + (recMin - recList.count), "needs at least " + recMin + " songs, " + (recMin - recList.count) + " to go")
            : recUnmatched > 0 ? tr(recUnmatched + " bài chưa có bản online, bạn sẽ không nghe được", recUnmatched + " song" + (recUnmatched > 1 ? "s have" : " has") + " no online version, swap it out")
            : recTo.length === 0 ? tr("chọn người nhận trên nhãn băng", "pick who gets it on the tape label") : ""

        function startRecord() {
            boxOpen = false; flyIdx = -1; fly = 0; playing = false; reading = false;
            recShown = true; recSent = ""; recPanel = ""; recSel = -1;
            mode = "record";
        }
        function leaveRecord() {
            recPanel = ""; recSel = -1; recHoverRow = -1; recHoverAct = "";
            mode = "shelf";
            recHide.restart();
        }
        // trạng thái chụp recwrite: đợi camera xuống bàn rồi mới viết; NUTSTY_DEMO_INK=0..1 dừng bút ở tiến độ đó
        Timer { id: recWriteT; interval: 1300; onTriggered: { win.addSong(9); if (Quickshell.env("NUTSTY_DEMO_INK")) recFreezeT.start(); } }
        Timer { id: recFreezeT; interval: 700; onTriggered: { inkAnim.stop(); win.recInk = Number(Quickshell.env("NUTSTY_DEMO_INK")); } }
        Timer { id: recHide; interval: 1000; onTriggered: if (win.mode !== "record") win.recShown = false }
        function addSong(lib) {
            var s = sampleLib[lib];
            if (recHas(lib) || !recFits(s.dur)) return;
            inkAnim.complete();
            recList.append({ title: s.title, artist: s.artist, dur: s.dur, clipStart: 0, clipEnd: s.dur, yt: s.yt, lib: lib, letter: "", pinAt: -1, pinText: "" });
            recRev++;
            recInkIdx = recList.count - 1;
            recInk = 0;
            inkAnim.restart();
        }
        function removeSong(i) {
            recPanel = ""; recSel = -1; recHoverRow = -1; recHoverAct = "";
            recList.remove(i);
            recRev++;
        }
        // điền nhanh cho bảng thử: n bài đầu kho (bỏ bài chưa có bản online), kèm một thư và một ghim
        function recFill(n, extras) {
            inkAnim.stop(); recInkIdx = -1; recInk = 1;
            recList.clear();
            for (var i = 0; i < sampleLib.length && recList.count < n; i++) {
                var s = sampleLib[i];
                if (!s.yt || !recFits(s.dur)) continue;
                recList.append({ title: s.title, artist: s.artist, dur: s.dur, clipStart: 0, clipEnd: s.dur, yt: s.yt, lib: i, letter: "", pinAt: -1, pinText: "" });
                recRev++;
            }
            if (extras && recList.count > 2) {
                recList.setProperty(1, "letter", tr("Bài này tớ nghe suốt mùa thi, giờ tới lượt cậu.", "I played this all through exams, your turn now."));
                recList.setProperty(2, "pinAt", 74);
                recList.setProperty(2, "pinText", tr("đoạn này nè!", "this part!"));
                recRev++;
            }
        }
        function words(t) { var s = t.trim(); return s === "" ? 0 : s.split(/\s+/).length; }
        function wordCap(t, n) {
            // giữ nguyên khoảng trắng người viết gõ, chỉ cắt khi vượt số chữ
            var m = t.match(/\S+\s*/g) || [];
            return m.length <= n ? t : m.slice(0, n).join("").replace(/\s+$/, "");
        }
        // bút viết: đưa ngòi tới đầu dòng, chữ hiện dần theo ngòi, xong thì đặt bút xuống
        SequentialAnimation {
            id: inkAnim
            PauseAnimation { duration: win.lite ? 0 : 440 }
            NumberAnimation {
                target: win; property: "recInk"; from: 0; to: 1
                duration: win.lite ? 0 : (win.recProf ? win.recProf.T * 1000 : Math.max(500, win.recInkW * 9))
                easing.type: Easing.Linear
            }
            PauseAnimation { duration: win.lite ? 0 : 160 }
            ScriptAction { script: win.recInkIdx = -1 }
        }
        // ---- viết tay theo kiểu Tegaki (github.com/KurtGokhan/tegaki): vẽ dòng chữ ra ảnh, bào mỏng nét còn 1 px
        // (Zhang-Suen), lần theo xương nét thành từng nét bút theo thứ tự viết (thân chữ trái sang phải, dấu
        // và chấm viết sau từng chữ), rồi cho ngòi chạy dọc các nét theo thời gian. Mực lộ ra qua mặt nạ là
        // chính các nét đã đi qua, tô dày hơn nét thật (clip-to-text), nên chữ hiện ra đúng font Bad Script.
        property var recProf: null                      // { strokes: [[x,y,...]], tl: [...], T: giây }
        readonly property real recT: recProf ? recInk * recProf.T : 0
        FontMetrics { id: hm; font.family: win.handFont; font.pixelSize: 15 }
        FontMetrics { id: hm13; font.family: win.handFont; font.pixelSize: 13 }
        readonly property real recBase: hm.ascent       // đường chân chữ trong dòng (px từ đỉnh dòng)
        // vị trí ngòi lúc t: { x, y, down } theo toạ độ dòng chữ
        function recTipAt(t) {
            var P = recProf;
            if (!P || P.tl.length === 0) return { x: 0, y: recBase - 4, down: false };
            for (var i = 0; i < P.tl.length; i++) {
                var e = P.tl[i];
                if (t > e.t1 && i < P.tl.length - 1) continue;
                var u = e.t1 > e.t0 ? Math.max(0, Math.min(1, (t - e.t0) / (e.t1 - e.t0))) : 1;
                if (e.hop) {
                    var w = u * u * (3 - 2 * u);
                    return { x: e.ax + (e.bx - e.ax) * w, y: e.ay + (e.by - e.ay) * w, down: false };
                }
                return Object.assign(strokePt(P.strokes[e.s], P.lens[e.s], u), { down: true });
            }
            return { x: 0, y: recBase, down: false };
        }
        function strokePt(st, ln, u) {
            var L = ln[ln.length - 1] * u, k = 1;
            while (k < ln.length - 1 && ln[k] < L) k++;
            var seg = ln[k] - ln[k - 1], f = seg > 0 ? (L - ln[k - 1]) / seg : 0;
            return { x: st[2 * k - 2] + (st[2 * k] - st[2 * k - 2]) * f, y: st[2 * k - 1] + (st[2 * k + 1] - st[2 * k - 1]) * f };
        }
        Canvas {
            id: recProbe
            readonly property real sc: 2                  // hệ số vẽ logic; tỉ lệ thật trong imageData tự đo từ mốc đỏ
            readonly property real padY: 4                // chừa lề trên cho dấu cao tiếng Việt
            // mốc hiệu chuẩn màu đỏ dưới dòng chữ: tìm tâm mốc trong imageData để suy ra tỉ lệ thật, không đoán theo dpr
            readonly property real calX: 10
            readonly property real calY: 40
            readonly property real calW: 100
            readonly property real calH: 4
            // đủ chỗ cho vùng chữ + mốc (240x46 px logic) ở mọi màn hình tới 3x mà không bị getImageData cắt
            x: -6000; width: 1440; height: 280
            property string num: ""
            property string ttl: ""
            property bool pending: false
            // vị trí chữ lấy thẳng từ hàng QML (Text đặt chân chữ theo baselineOffset, không phải ascent)
            property real nb: 0
            property real tx: 0
            property real tb: 0
            function measure(n, t, nBase, tX, tBase) { win.recProf = null; num = n + "."; ttl = t; nb = nBase; tx = tX; tb = tBase; pending = true; requestPaint(); }
            onPaint: {
                var c = getContext("2d");
                c.reset();
                c.clearRect(0, 0, width, height);
                c.scale(sc, sc);
                c.fillStyle = "#ff0000";
                c.fillRect(calX, calY, calW, calH);
                c.fillStyle = "#000000";
                // cùng chỗ đặt chữ như hàng QML: số 13 px đáy thẳng hàng với tên bài 15 px, cách 4 px
                c.font = "13px '" + win.handFont + "'";
                c.fillText(num, 0, nb + padY);
                c.font = "15px '" + win.handFont + "'";
                c.fillText(ttl, tx, tb + padY);
            }
            // getImageData phát lại painted ngay trong lúc chạy: cờ pending để chỉ dựng nét một lần mỗi lần đo
            onPainted: {
                if (!pending || ttl === "") return;
                pending = false;
                var img = getContext("2d").getImageData(0, 0, width, height);
                win.recProf = HW.build(img, img.width, img.height, sc, hm.ascent, {
                    cx: calX + calW / 2, cy: calY + calH / 2, padY: padY
                });
            }
        }

        // điểm trên bìa (px trong khung bìa) sang toạ độ bàn: bìa xoay quanh tâm
        function cardPt(lx, ly) {
            var q = rec.jcard, a = q.rot * Math.PI / 180;
            var dx = lx - q.w / 2, dy = ly - q.h / 2;
            return Qt.point(q.cx + dx * Math.cos(a) - dy * Math.sin(a), q.cy + dx * Math.sin(a) + dy * Math.cos(a));
        }
        // hàng trên bìa: đáy dòng (px), cột trái mặt A, cột phải mặt B (đo trên bìa thật, make_blank.py)
        readonly property real recPitch: (7.69 - 2.27) / 11 * 46
        function rowBase(r) { return 2.27 * 46 + recPitch * (r + 1) - 3; }
        function colX(side) { return side === 0 ? 0.32 * 46 : 5.36 * 46; }
        readonly property real colW: 4.62 * 46

        Timer {
            interval: 50; repeat: true
            running: win.playing && !win.reading && win.mode === "listen"
            onTriggered: {
                win.pos += 0.05 * win.demoSpeed;
                if (win.pos >= win.tracks[win.trackIdx].dur) win.endOfTrack();
            }
        }

        Item {
        id: canvas
        anchors.fill: parent
        clip: true

        // ---- thế giới cao hai màn: tường + kệ ở trên, mặt bàn ở dưới; chọn băng thì nhìn xuống ----
        Item {
            id: world
            width: parent.width; height: 1560
            y: win.mode === "shelf" ? 0 : -780
            Behavior on y { enabled: !win.lite; NumberAnimation { duration: 950; easing.type: Easing.InOutCubic } }

            // ======== TƯỜNG VÀ KỆ (ảnh render Blender, chữ và bìa ghép đè bằng QML) ========
            Item {
                id: wallView
                width: 1000; height: 780

                // tường và kệ trống trơn; mọi thứ khác ghép lên theo dữ liệu
                Image { anchors.fill: parent; source: "render/wall_bg.png"; smooth: true; mipmap: true }

                // bìa nhạc nằm dưới lỗ khoét của mảnh giấy tương ứng
                Repeater {
                    model: [
                        { k: "top0", g: "top0", src: win.topSongs.length > 0 ? win.topSongs[0].cover : "" },
                        { k: "top1", g: "top1", src: win.topSongs.length > 1 ? win.topSongs[1].cover : "" },
                        { k: "top2", g: "top2", src: win.topSongs.length > 2 ? win.topSongs[2].cover : "" },
                        { k: "album", g: "album", src: win.favAlbum ? win.favAlbum.cover : "" },
                        { k: "artist", g: "artist", src: "artist.png" },
                        { k: "new0", g: "new0", src: win.newFinds.length > 0 ? win.newFinds[0].cover : "" },
                        { k: "new1", g: "new1", src: win.newFinds.length > 1 ? win.newFinds[1].cover : "" }
                    ]
                    Image {
                        readonly property var q: win.lay.wall.holes[modelData.k]
                        visible: win.groupOn(modelData.g)
                        x: q.cx - q.w / 2 - 2; y: q.cy - q.h / 2 - 2
                        width: q.w + 4; height: q.h + 4
                        rotation: q.rot
                        source: visible ? modelData.src : ""
                        fillMode: Image.PreserveAspectCrop
                        smooth: true; mipmap: true
                    }
                }
                // từng mảng giấy (ảnh render riêng, bóng đổ lên tường đi kèm): không dữ liệu thì không dán
                Repeater {
                    model: Object.keys(win.lay.wall.groups)
                    Image {
                        readonly property var r: win.lay.wall.groups[modelData]
                        visible: win.groupOn(modelData)
                        x: r[0]; y: r[1]; width: r[2]; height: r[3]
                        source: "render/w_" + modelData + ".png"
                        smooth: true; mipmap: true
                    }
                }

                // dãy hộp trên kệ: ảnh n hộp đầu xếp từ trái
                Image {
                    readonly property var r: win.lay.wall.shelfRect
                    x: r[0]; y: r[1]; width: r[2] - r[0]; height: r[3] - r[1]
                    visible: shelf.count > 0
                    source: "render/soft/shelf" + Math.min(shelf.count, win.shelfMax) + ".png"
                    smooth: true
                }

                // vá từng ô khi hộp khác ảnh mặc định: đã bóc màng, màng ngả vàng, đang ngả ra, đã rút ra, đã gửi trả.
                // ảnh ô render với hộp hàng xóm là holdout (trong suốt nhưng vẫn đổ bóng), nên chỉ đè lên
                // đúng hộp này và mảng tường quanh nó; hàng xóm thật lộ ra từ ảnh nền
                Repeater {
                    model: shelf
                    Item {
                        id: slotItem
                        readonly property var c: win.lay.wall.cases[Math.max(0, index)]
                        readonly property string kind: !model.isNew ? "" : (model.daysLeft <= 3 && c.new ? "o" : "w")
                        readonly property string tag: kind === "o" ? "old" : (kind === "w" ? "wrap" : "plain")
                        // cuộn khác đứng ở ô này (đã sắp xếp, lôi từ hộp lên): ảnh render sẵn slot<i>_a<art>
                        readonly property bool moved: tag === "plain" && model.art !== index
                        readonly property bool changed: kind !== (c.new ? "w" : "") || moved
                        readonly property bool gone: model.returned || win.flyIdx === index || (win.dragKind === "shelf" && win.dragIdx === index)
                                                     || (win.settling && win.settleIdx === index) || win.sliding(index)
                        readonly property real tip: caseRep.count > index && caseRep.itemAt(index) !== null ? caseRep.itemAt(index).tip : 0
                        // rê chuột: lật qua các tư thế ngả render sẵn, hoà giữa hai khung kề nhau cho mượt
                        readonly property real ft: tip * win.tipFrames
                        readonly property int f0: Math.floor(ft)
                        readonly property int f1: Math.min(win.tipFrames, f0 + 1)
                        function frame(f) { return "render/soft/slot" + index + "_" + (moved ? "a" + model.art : tag) + (f > 0 ? "_t" + f : "") + ".png"; }
                        visible: changed || gone || tip > 0
                        clip: true
                        x: c.slot[0]; y: c.slot[1]; height: c.slot[3]
                        // ô cuối dãy: hộp kế bên đổ bóng trong ảnh này nhưng không có trên kệ, cắt ngay mép phải hộp
                        width: index < shelf.count - 1 ? c.slot[2] : c.cut[0] + c.cut[2] + 1 - c.slot[0]
                        Image {
                            width: slotItem.c.slot[2]; height: slotItem.c.slot[3]
                            source: slotItem.visible ? (slotItem.gone ? "render/soft/slot" + index + "_empty.png" : slotItem.frame(slotItem.f0)) : ""
                            smooth: true
                        }
                        Image {
                            width: slotItem.c.slot[2]; height: slotItem.c.slot[3]
                            visible: !slotItem.gone && slotItem.ft > slotItem.f0
                            source: visible ? slotItem.frame(slotItem.f1) : ""
                            opacity: slotItem.ft - slotItem.f0
                            smooth: true
                        }
                    }
                }

                // chữ gáy viết tay trên từng hộp; khi hộp ngả, khung chữ bám theo gáy đã render ở từng tư thế
                Repeater {
                    id: caseRep
                    model: shelf
                    Item {
                        id: caseItem
                        readonly property var c: win.lay.wall.cases[Math.max(0, index)]
                        readonly property bool hot: win.hoverIdx === index && win.flyIdx === -1
                        // rê chuột: ngón tay móc đầu hộp, hộp ngả ra phía mình quanh mép đáy
                        property real tip: hot ? 1 : 0
                        Behavior on tip { NumberAnimation { duration: win.lite ? 0 : (caseItem.hot ? 300 : 220); easing.type: Easing.OutCubic } }
                        function sp(f) { return f <= 0 ? c.spine : c.tipSpine[f - 1]; }
                        readonly property real ft: tip * win.tipFrames
                        readonly property int f0: Math.floor(ft)
                        readonly property var a: sp(f0)
                        readonly property var b: sp(Math.min(win.tipFrames, f0 + 1))
                        readonly property real u: ft - f0
                        readonly property real sx: a[0] + (b[0] - a[0]) * u
                        readonly property real sy: a[1] + (b[1] - a[1]) * u
                        readonly property real sh: (a[3] - a[1]) + ((b[3] - b[1]) - (a[3] - a[1])) * u
                        readonly property real h0: c.spine[3] - c.spine[1]
                        visible: win.flyIdx !== index && !model.returned && !(win.dragKind === "shelf" && win.dragIdx === index)
                                 && !(win.settling && win.settleIdx === index) && !win.sliding(index)
                        SpineText {
                            x: caseItem.sx; y: caseItem.sy
                            width: caseItem.c.spine[2] - caseItem.c.spine[0]
                            height: caseItem.h0
                            transform: Scale { yScale: caseItem.sh / caseItem.h0 }
                            title: win.locale === "vi" ? model.titleVi : model.titleEn
                            who: model.sender
                        }
                    }
                }
                // hộp bị dạt sang ô khác: ảnh cắt rời trượt từ chỗ cũ tới ô mới, ô mới để trống tới lúc chạm
                Repeater {
                    id: slideRep
                    model: shelf
                    Item {
                        id: sl
                        readonly property int art: model.art
                        readonly property var c: win.lay.wall.cases[Math.max(0, index)]
                        property real off: 0
                        readonly property bool sliding: off !== 0
                        NumberAnimation { id: slideAnim; target: sl; property: "off"; to: 0; duration: win.slideMs; easing.type: Easing.OutCubic }
                        Connections {
                            target: win
                            function onShelfShifted(m) {
                                if (m[sl.art] === undefined) return;
                                slideAnim.stop();
                                sl.off += m[sl.art];      // đang trượt dở thì nối tiếp từ chỗ đang đứng
                                slideAnim.start();
                            }
                        }
                        visible: sliding
                        // bóng chân hộp đi cùng hộp, không đợi trượt xong mới hiện
                        Image {
                            x: sl.c.slot[0] + sl.off; y: sl.c.slot[1]
                            width: sl.c.slot[2]; height: sl.c.slot[3]
                            source: sl.visible ? "render/soft/shadow" + Math.max(0, index) + ".png" : ""
                            smooth: true
                        }
                        CaseCut {
                            x: sl.c.cut[0] + sl.off; y: sl.c.cut[1]
                            width: sl.c.cut[2]; height: sl.c.cut[3]
                            idx: index; art: sl.art
                            title: win.locale === "vi" ? model.titleVi : model.titleEn
                            who: model.sender
                        }
                    }
                }

                // nhấn, kéo, bấm trên cả dãy kệ: một vùng chung (ô kệ đổi cuộn giữa lúc kéo, vùng riêng từng ô sẽ mất chuột)
                MouseArea {
                    id: shelfPad
                    readonly property var c0: win.lay.wall.cases[0]
                    readonly property var c6: win.lay.wall.cases[win.shelfMax - 1]
                    x: c0.cut[0] - 10; y: c0.cut[1] - 70
                    width: c6.cut[0] + c6.cut[2] + 10 - x; height: c0.cut[3] + 110
                    // lúc chụp tự động: tắt chuột thật để ảnh chụp không bị con trỏ của người dùng chen vào
                    enabled: win.mode === "shelf" && win.flyIdx === -1 && !win.boxOpen && Quickshell.env("NUTSTY_DEMO_SHOT") === null
                    preventStealing: true
                    cursorShape: win.dragKind !== "" ? Qt.ClosedHandCursor : Qt.ArrowCursor
                    property point p0
                    property int pick: -1
                    onPressed: (m) => { p0 = Qt.point(m.x, m.y); var q = mapToItem(wallView, m.x, m.y); pick = win.slotAt(q.x, q.y); win.dragEnded = false; }
                    onPositionChanged: (m) => {
                        var q = mapToItem(wallView, m.x, m.y);
                        if (win.dragKind === "" && win.movable(pick) && Math.hypot(m.x - p0.x, m.y - p0.y) > 8) win.startDrag("shelf", pick, q.x, q.y);
                        else if (win.dragKind === "shelf") win.dragMove(q.x, q.y);
                    }
                    onReleased: if (win.dragKind === "shelf") win.endDrag()
                    onCanceled: if (win.dragKind === "shelf") win.endDrag()
                    onClicked: if (!win.dragEnded && pick >= 0 && pick < shelf.count && !shelf.get(pick).returned) win.openTape(pick)
                }
                // vùng rê chuột đứng yên theo ô kệ: hộp ngả ra không kéo vùng chạm theo,
                // nên chuột ở sát mép không làm hộp bật tới bật lui. Không nhận nút: nhấn rơi xuống shelfPad
                Repeater {
                    model: shelf
                    MouseArea {
                        readonly property var c: win.lay.wall.cases[Math.max(0, index)]
                        x: c.cut[0]; y: c.cut[1] - 12
                        width: c.cut[2]; height: c.cut[3] + 12
                        visible: !model.returned && win.dragKind === ""
                        acceptedButtons: Qt.NoButton
                        hoverEnabled: true
                        cursorShape: win.movable(index) ? Qt.OpenHandCursor : Qt.PointingHandCursor
                        onContainsMouseChanged: {
                            if (win.dragKind !== "") return;
                            if (containsMouse) win.hoverIdx = index;
                            else if (win.hoverIdx === index) win.hoverIdx = -1;
                        }
                    }
                }

                // băng quá hạn chưa bóc đã gửi trả: mẩu phiếu bút chì dựng ở chỗ trống, bấm để cất đi
                Repeater {
                    model: shelf
                    Item {
                        id: slipItem
                        readonly property var s: win.lay.wall.slip
                        // phiếu render ở ô 0; dời tới giữa gáy của ô này
                        readonly property var c: win.lay.wall.cases[Math.max(0, index)]
                        readonly property real dx: (c.spine[0] + c.spine[2]) / 2 - s.text.cx
                        visible: model.returned
                        Image {
                            x: slipItem.s.rect[0] + slipItem.dx; y: slipItem.s.rect[1]
                            width: slipItem.s.rect[2]; height: slipItem.s.rect[3]
                            source: slipItem.visible ? "render/slip.png" : ""
                            smooth: true
                        }
                        Column {
                            x: slipItem.s.text.cx + slipItem.dx - width / 2
                            y: slipItem.s.text.cy - height / 2
                            width: slipItem.s.text.w
                            rotation: slipItem.s.text.rot
                            spacing: -3
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: win.tr("đã gửi trả", "sent back to")
                                font.family: win.handFont; font.pixelSize: 10
                                color: Qt.rgba(0.2, 0.15, 0.11, 0.8)
                            }
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: model.sender
                                fontSizeMode: Text.HorizontalFit; minimumPixelSize: 8
                                font.family: win.handFont; font.pixelSize: 12
                                color: Qt.rgba(0.2, 0.15, 0.11, 0.86)
                            }
                        }
                        MouseArea {
                            x: slipItem.s.rect[0] + slipItem.dx; y: slipItem.s.rect[1]
                            width: slipItem.s.rect[2]; height: slipItem.s.rect[3]
                            enabled: model.returned && win.mode === "shelf"
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.clearSlip(index)
                        }
                    }
                }

                // ---- chữ viết tay trên giấy dán (chỉ khi mảng đó có dữ liệu) ----
                WallText { k: "capTop"; visible: win.groupOn("capTop"); size: 15; text: win.tr("nghe nhiều nhất tháng này", "most played this month") }
                WallText { k: "capAlbum"; visible: win.groupOn("album"); size: 15; text: win.tr("album nghe trọn nhiều nhất", "most finished album") }
                WallText { k: "capArtist"; visible: win.groupOn("artist"); size: 15; text: win.tr("nghệ sĩ của bạn", "your artist") }
                WallText { k: "capNew"; visible: win.groupOn("capNew"); size: 15; text: win.tr("mới tìm ra tuần này", "new finds this week") }
                WallText { k: "capShelf"; size: 14; text: win.tr("kệ băng của Hiếu", "Hieu's tape shelf") }
                Repeater {
                    model: win.topSongs.length
                    WallText {
                        k: "top" + index
                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 14
                            spacing: -2
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: win.topSongs[index].title; elide: Text.ElideRight
                                font.family: win.handFont; font.pixelSize: 15; color: win.ink
                            }
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: win.tr(win.topSongs[index].plays + " lần", win.topSongs[index].plays + " plays")
                                font.family: win.handFont; font.pixelSize: 12; color: win.inkSoft
                            }
                        }
                    }
                }
                WallText {
                    k: "artist"; size: 16
                    visible: win.favArtist !== null
                    text: win.favArtist ? win.favArtist.name + "  ·  " + win.tr(win.favArtist.plays + " lần", win.favArtist.plays + " plays") : ""
                }
                Repeater {
                    model: win.newFinds.length
                    WallText { k: "new" + index; size: 14; text: win.newFinds[index].title }
                }
                Repeater {
                    model: win.newFinds.length
                    WallText {
                        k: "sticker" + index; size: 15; color: "#fbf3ea"; family: win.serifFont; pad: -14
                        text: win.tr("mới", "new")
                    }
                }
                Repeater {
                    model: win.lyricLines.length
                    WallText {
                        k: "lyric" + index
                        Column {
                            anchors.fill: parent
                            anchors.margins: 9
                            spacing: 4
                            Text {
                                width: parent.width
                                text: win.tr(win.lyricLines[index].vi, win.lyricLines[index].en)
                                wrapMode: Text.WordWrap
                                font.family: win.handFont; font.pixelSize: 15; lineHeight: 0.92
                                color: win.ink
                            }
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignRight
                                text: "— " + win.lyricLines[index].song
                                elide: Text.ElideRight
                                font.family: win.handFont; font.pixelSize: 11; color: win.inkSoft
                            }
                        }
                    }
                }
                WallText {
                    k: "month"
                    visible: win.monthTotal !== null
                    Column {
                        x: 14; y: 16
                        width: parent.width - 22
                        spacing: -2
                        visible: win.monthTotal !== null
                        Text {
                            text: win.tr("tháng 12", "December")
                            font.family: win.handFont; font.pixelSize: 14; color: win.inkSoft
                        }
                        Text {
                            text: win.monthTotal ? win.tr(Number(win.monthTotal.minutes).toLocaleString(Qt.locale("vi_VN"), "f", 0) + " phút",
                                                          Number(win.monthTotal.minutes).toLocaleString(Qt.locale("en_US"), "f", 0) + " minutes") : ""
                            font.family: win.handFont; font.pixelSize: 22; color: win.ink
                        }
                        Text {
                            text: win.monthTotal ? win.tr(win.monthTotal.songs + " bài khác nhau", win.monthTotal.songs + " different songs") : ""
                            font.family: win.handFont; font.pixelSize: 13; color: win.inkSoft
                        }
                    }
                }
                // tên album viết bút chì thẳng lên tường dưới bìa
                Text {
                    readonly property var q: win.lay.wall.holes.album
                    visible: win.favAlbum !== null
                    width: q.w
                    x: q.cx - q.w / 2; y: q.cy + q.h / 2 + 3
                    rotation: q.rot
                    horizontalAlignment: Text.AlignHCenter
                    text: win.favAlbum ? win.favAlbum.title : ""
                    elide: Text.ElideRight
                    font.family: win.handFont; font.pixelSize: 14
                    color: Qt.rgba(0.2, 0.15, 0.11, 0.82)
                }

                // ai đó viết bút chì lên tường cạnh kệ, mũi tên vòng về mấy cuộn còn bọc màng
                Item {
                    id: scrawl
                    readonly property var c0: win.lay.wall.cases[0]
                    readonly property var cl: win.lay.wall.cases[Math.max(0, shelf.count - 1)]
                    readonly property real tx: cl.cut[0] + cl.cut[2] + 34
                    readonly property real ty: cl.cut[1] + 2
                    readonly property color lead: Qt.rgba(0.2, 0.15, 0.11, 0.74)
                    // mép trên cao nhất của dãy hộp: mũi tên luôn đi phía trên, không vẽ đè lên băng
                    readonly property real capY: {
                        var t = 1e9;
                        for (var i = 0; i < Math.max(1, shelf.count); i++) t = Math.min(t, win.lay.wall.cases[i].cut[1]);
                        return t;
                    }
                    readonly property string expSender: win.expiringIdx >= 0 ? shelf.get(win.expiringIdx).sender : ""
                    readonly property int expDays: win.expiringIdx >= 0 ? shelf.get(win.expiringIdx).daysLeft : 0
                    visible: shelf.count > 0
                    anchors.fill: parent
                    Text {
                        id: scrawlText
                        x: scrawl.tx; y: scrawl.ty
                        width: Math.max(160, 616 - scrawl.tx)
                        wrapMode: Text.WordWrap
                        rotation: -2.5
                        transformOrigin: Item.TopLeft
                        text: win.newCount > 0
                              ? (win.newSenders.length > 2
                                 ? win.tr(win.newCount + " cuộn mới từ " + win.newSenders.length + " bạn", win.newCount + " new tapes from " + win.newSenders.length + " friends")
                                 : win.tr(win.newCount + " cuộn mới, còn bọc màng", win.newCount + (win.newCount === 1 ? " new tape, still wrapped" : " new tapes, still wrapped")))
                              : win.tr("rút một cuộn ra nghe lại", "pull one out to play again")
                        font.family: win.handFont; font.pixelSize: 19
                        color: scrawl.lead
                    }
                    Text {
                        x: scrawl.tx + 6; y: scrawl.ty + 28
                        width: Math.max(154, 610 - scrawl.tx)
                        wrapMode: Text.WordWrap
                        rotation: -2.5
                        transformOrigin: Item.TopLeft
                        visible: win.newCount > 0
                        text: {
                            if (win.expiringIdx >= 0) {
                                if (win.expiringCount > 1) {
                                    var more = win.expiringCount - 1;
                                    return scrawl.expDays <= 1
                                        ? win.tr("của " + scrawl.expSender + " còn 1 ngày (+" + more + " cuộn nữa)", scrawl.expSender + "'s goes back tomorrow (+" + more + ")")
                                        : win.tr("của " + scrawl.expSender + " còn " + scrawl.expDays + " ngày (+" + more + " cuộn nữa)", scrawl.expSender + "'s has " + scrawl.expDays + "d left (+" + more + ")");
                                }
                                return scrawl.expDays <= 1
                                    ? win.tr("cuộn của " + scrawl.expSender + " còn 1 ngày là gửi trả", scrawl.expSender + "'s goes back tomorrow")
                                    : win.tr("cuộn của " + scrawl.expSender + " còn " + scrawl.expDays + " ngày", scrawl.expSender + "'s has " + scrawl.expDays + " days left");
                            }
                            if (win.newSenders.length === 1)
                                return win.tr("của " + win.newSenders[0] + " gửi, rút ra để nghe", "from " + win.newSenders[0] + ", pull it out");
                            if (win.newSenders.length === 2)
                                return win.tr("của " + win.newSenders[0] + " & " + win.newSenders[1] + " gửi", "from " + win.newSenders[0] + " & " + win.newSenders[1]);
                            if (win.newSenders.length > 2)
                                return win.tr("từ " + win.newSenders[0] + ", " + win.newSenders[1] + " & " + (win.newSenders.length - 2) + " bạn khác", "from " + win.newSenders[0] + ", " + win.newSenders[1] + " & " + (win.newSenders.length - 2) + " others");
                            return win.tr("bạn bè gửi, rút ra để nghe", "from friends, pull one out");
                        }
                        font.family: win.handFont; font.pixelSize: 15
                        color: scrawl.lead
                    }
                    // mũi tên chì: vòng qua đầu các hộp, chỉ xuống cuộn mới đầu tiên
                    Shape {
                        visible: win.newCount > 0
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            id: arrowPath
                            readonly property real ex: scrawl.c0.cut[0] + scrawl.c0.cut[2] * 0.5
                            readonly property real ey: scrawl.capY - 12
                            readonly property real c2x: ex + 90
                            readonly property real c2y: scrawl.capY - 44
                            // đầu mũi tên theo đúng hướng tiếp tuyến cuối đường cong: hai nét ngắn xoè ±26 độ
                            readonly property real back: Math.atan2(c2y - ey, c2x - ex)
                            readonly property real hl: 12
                            strokeColor: scrawl.lead; strokeWidth: 1.7
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                            startX: scrawl.tx - 6; startY: scrawl.ty + 2
                            PathCubic {
                                x: arrowPath.ex; y: arrowPath.ey
                                control1X: scrawl.tx - 14; control1Y: scrawl.capY - 44
                                control2X: arrowPath.c2x; control2Y: arrowPath.c2y
                            }
                            PathMove {
                                x: arrowPath.ex + arrowPath.hl * Math.cos(arrowPath.back + 0.45)
                                y: arrowPath.ey + arrowPath.hl * Math.sin(arrowPath.back + 0.45)
                            }
                            PathLine { x: arrowPath.ex; y: arrowPath.ey }
                            PathLine {
                                x: arrowPath.ex + arrowPath.hl * Math.cos(arrowPath.back - 0.45)
                                y: arrowPath.ey + arrowPath.hl * Math.sin(arrowPath.back - 0.45)
                            }
                        }
                    }
                }

                // kệ trống chưa có cuộn nào: dòng chữ chì châm chọc viết thẳng lên tường chỗ đặt băng, bấm để đổi câu
                Item {
                    id: emptyShelfNote
                    visible: shelf.count === 0
                    x: 44; y: 520; width: 282; height: 196
                    readonly property color lead: Qt.rgba(0.2, 0.15, 0.11, 0.78)
                    readonly property color leadSoft: Qt.rgba(0.2, 0.15, 0.11, 0.54)
                    Column {
                        width: parent.width
                        spacing: 10
                        rotation: -1.8
                        transformOrigin: Item.TopLeft
                        Item {
                            width: parent.width
                            height: emptyQuoteTxt.implicitHeight + (win.emptyMsgIdx === 0 ? 34 : 4)
                            Text {
                                id: emptyQuoteTxt
                                width: parent.width
                                wrapMode: Text.WordWrap
                                lineHeight: 1.18
                                text: win.emptyMsgIdx === 0
                                    ? win.tr("Hả?! Thật hả? Không ai tặng bạn tôi mixtape, thật đáng thương",
                                             "Wait, really? Nobody gave my friend a mixtape? How tragic")
                                    : win.emptyMsgIdx === 1
                                        ? win.tr("Ở đây mốc meo rồi, ra chạm cỏ mà có bạn tặng quà đi chứ!",
                                                 "It's getting dusty here—go touch some grass and make friends to gift you tapes!")
                                        : win.tr("Này mới tải app hả? Nên chưa có bạn chứ gì? Vì vậy nên mời bạn tải app để gửi nhau mixtape đê!",
                                                 "Just installed the app? No friends yet, huh? Invite them over to swap mixtapes!")
                                font.family: win.handFont; font.pixelSize: 18
                                color: emptyQuoteMa.containsMouse ? Qt.rgba(0.14, 0.1, 0.08, 0.92) : emptyShelfNote.lead
                            }
                            // nét vẽ chì biểu cảm khinh bỉ / liếc ngang cho câu 1 (vector thuần, không dùng emoji)
                            Shape {
                                visible: win.emptyMsgIdx === 0
                                x: 8; y: emptyQuoteTxt.implicitHeight + 5
                                width: 54; height: 26
                                preferredRendererType: Shape.CurveRenderer
                                // hai mắt hí liếc ngang sang phải
                                ShapePath {
                                    strokeColor: emptyShelfNote.lead; strokeWidth: 1.75; fillColor: "transparent"
                                    capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                    // mí trên phẳng mắt trái + vòng dưới
                                    startX: 2; startY: 7
                                    PathLine { x: 18; y: 7.5 }
                                    PathMove { x: 4; y: 7.5 }
                                    PathQuad { x: 16; y: 7.8; controlX: 10; controlY: 16 }
                                    // mí trên phẳng mắt phải + vòng dưới
                                    PathMove { x: 30; y: 6.5 }
                                    PathLine { x: 46; y: 6 }
                                    PathMove { x: 32; y: 6.5 }
                                    PathQuad { x: 44; y: 6.3; controlX: 38; controlY: 15 }
                                    // lông mày phải nhướng nhẹ khinh bỉ
                                    PathMove { x: 30; y: 2.5 }
                                    PathQuad { x: 45; y: 1.5; controlX: 38; controlY: -1 }
                                    // miệng méo nhỏ đầy phán xét
                                    PathMove { x: 19; y: 21 }
                                    PathQuad { x: 31; y: 19.5; controlX: 25; controlY: 22.5 }
                                }
                                // con ngươi liếc sát mép phải
                                ShapePath {
                                    strokeColor: "transparent"; fillColor: emptyShelfNote.lead
                                    startX: 13.5; startY: 8.2
                                    PathArc { x: 13.5; y: 12.2; radiusX: 2; radiusY: 2 }
                                    PathArc { x: 13.5; y: 8.2; radiusX: 2; radiusY: 2 }
                                    PathMove { x: 41.5; y: 7.2 }
                                    PathArc { x: 41.5; y: 11.2; radiusX: 2; radiusY: 2 }
                                    PathArc { x: 41.5; y: 7.2; radiusX: 2; radiusY: 2 }
                                }
                            }
                            MouseArea {
                                id: emptyQuoteMa
                                anchors.fill: parent
                                enabled: win.mode === "shelf"
                                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: win.emptyMsgIdx = (win.emptyMsgIdx + 1) % 3
                            }
                        }

                        // gợi ý nhẹ dẫn sang cuộn băng trắng đặt ngay bên phải
                        Item {
                            width: emptyCtaRow.implicitWidth; height: emptyCtaRow.implicitHeight
                            Row {
                                id: emptyCtaRow
                                spacing: 6
                                Text {
                                    text: win.tr("hoặc tự thu trước một cuộn gửi đi", "or record one to send first")
                                    font.family: win.handFont; font.pixelSize: 15
                                    font.underline: emptyRecMa.containsMouse
                                    color: emptyRecMa.containsMouse ? emptyShelfNote.lead : emptyShelfNote.leadSoft
                                }
                                Shape {
                                    width: 34; height: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        strokeColor: emptyRecMa.containsMouse ? emptyShelfNote.lead : emptyShelfNote.leadSoft
                                        strokeWidth: 1.5; fillColor: "transparent"
                                        capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                        startX: 1; startY: 8
                                        PathQuad { x: 31; y: 7; controlX: 16; controlY: 4 }
                                        PathMove { x: 25; y: 3 }
                                        PathLine { x: 31; y: 7 }
                                        PathLine { x: 24; y: 11.5 }
                                    }
                                }
                            }
                            MouseArea {
                                id: emptyRecMa
                                anchors.fill: parent; anchors.margins: -4
                                enabled: win.mode === "shelf"
                                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: win.startRecord()
                            }
                        }
                    }
                }

                // bộ cuộn băng trắng + bút bi đặt ngay khoảng trống giữa kệ: lối vào tự nhiên sang bàn thu băng tặng bạn
                // luôn giữ nguyên trên kệ kể cả khi mở hộp giày và bé Leo nhảy xuống đứng cạnh hộp
                Item {
                    id: recKitEntry
                    readonly property var rk: win.lay.wall.recKit
                    readonly property bool hot: recKitArea.containsMouse && win.mode === "shelf" && win.dragKind === "" && !win.boxOpen
                    visible: rk !== undefined
                    x: rk ? rk.rect[0] : 0
                    y: rk ? rk.rect[1] : 0
                    width: rk ? rk.rect[2] : 0
                    height: rk ? rk.rect[3] : 0

                    Item {
                        id: recKitArt
                        anchors.fill: parent
                        y: recKitEntry.hot ? -5 : 0
                        scale: recKitEntry.hot ? 1.028 : 1.0
                        transformOrigin: Item.Bottom
                        Behavior on y { enabled: !win.lite; NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
                        Behavior on scale { enabled: !win.lite; NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }

                        Image {
                            anchors.fill: parent
                            source: "render/wall_rec.png"
                            smooth: true; mipmap: true
                        }
                        // nếu đang thu dở cuộn băng trên bàn thì viết tên băng đúng trên dòng kẻ đầu tiên của nhãn trắng
                        Text {
                            readonly property var ln: recKitEntry.rk && recKitEntry.rk.line ? recKitEntry.rk.line : null
                            visible: recList.count > 0 && ln !== null
                            x: ln ? (ln[0] - recKitEntry.x) : 0
                            y: ln ? (ln[1] - recKitEntry.y - height + 7) : 0
                            width: ln ? Math.max(60, Math.hypot(ln[2] - ln[0], ln[3] - ln[1])) : 100
                            rotation: ln ? Math.atan2(ln[3] - ln[1], ln[2] - ln[0]) * 180 / Math.PI : 0
                            transformOrigin: Item.BottomLeft
                            text: win.recTitle
                            elide: Text.ElideRight
                            font.family: win.handFont; font.pixelSize: 11
                            color: Qt.rgba(0.13, 0.19, 0.42, 0.88)
                        }
                    }

                    // lời nhắc viết tay trên mép kệ gỗ ngay dưới cây bút (đồng bộ ngôn ngữ chữ viết tay của cả sảnh, không hộp nút cứng)
                    Text {
                        id: recKitHint
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: -24
                        y: parent.height - 16
                        rotation: -1.2
                        text: recList.count > 0
                            ? win.tr("làm tiếp cuộn băng · " + recList.count + " bài", "continue tape · " + recList.count + (recList.count === 1 ? " song" : " songs"))
                            : win.tr("thu băng tặng bạn", "make a mixtape")
                        font.family: win.handFont; font.pixelSize: 15
                        font.underline: recKitEntry.hot
                        color: recKitEntry.hot ? "#fff6e6" : Qt.rgba(0.95, 0.9, 0.82, 0.78)
                        Behavior on color { enabled: !win.lite; ColorAnimation { duration: 160 } }
                    }

                    MouseArea {
                        id: recKitArea
                        anchors.fill: parent
                        anchors.bottomMargin: -12
                        enabled: win.mode === "shelf" && win.dragKind === "" && !win.boxOpen
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.startRecord()
                    }
                }

                // hộp giày cuối kệ: kệ đầy thì cuộn cũ vào đây, nhãn ghi số cuộn bên trong.
                // bấm: nhấc nắp, dựng tựa tường sau hộp; tấm thẻ mục lục trồi lên rồi bay ra giữa màn hình (boxOverlay)
                Item {
                    id: shoeBox
                    readonly property var sh: win.lay.wall.shoe
                    readonly property bool hot: shoeArea.containsMouse && win.mode === "shelf"
                    // 0 = đóng; 1 = nắp đã dựng, thẻ đã bay ra giữa màn
                    // cuộn trong hộp đang ra/vào: nắp mở sẵn, thẻ nằm trong hộp
                    // nắp chờ linh vật nhảy khỏi nắp rồi mới nhấc, không nâng bé lên giữa lúc đang khom lấy đà
                    readonly property bool mascotAboard: hopper.down && hopper.hopP < 0.08
                    property real t: mascotAboard ? 0 : win.boxOpen ? 1 : (win.boxPick >= 0 ? 0.3 : 0)
                    Behavior on t { NumberAnimation { duration: win.lite ? 0 : 1300; easing.type: Easing.Linear } }
                    property real peek: (hot || win.dropBox) && !win.boxOpen ? 1 : 0     // rê chuột: nắp hé lên một chút
                    Behavior on peek { NumberAnimation { duration: win.lite ? 0 : 240; easing.type: Easing.OutQuint } }
                    function ramp(v, a, b) { var x = Math.max(0, Math.min(1, (v - a) / (b - a))); return x * x * (3 - 2 * x); }
                    readonly property real lift: ramp(t, 0, 0.3)         // nhấc thẳng lên
                    readonly property real back: ramp(t, 0.15, 0.5)      // lùi ra sau, nghiêng tựa tường
                    readonly property real rise: ramp(t, 0.3, 0.55)      // thẻ trồi khỏi miệng hộp
                    readonly property real fly: ramp(t, 0.55, 1)         // thẻ bay ra giữa màn, xung quanh tối lại
                    readonly property real midX: sh.lid[0] + sh.lid[2] / 2
                    visible: win.boxTapes.length > 0 || win.dragKind === "shelf"
                    anchors.fill: parent

                    // thân hộp: ảnh lúc đóng có sẵn bóng nắp; nhấc nắp thì hoà sang ảnh lòng hộp không nắp
                    Image {
                        x: shoeBox.sh.body[0]; y: shoeBox.sh.body[1]
                        width: shoeBox.sh.body[2]; height: shoeBox.sh.body[3]
                        source: shoeBox.visible ? "render/shoe_body.png" : ""
                        smooth: true; mipmap: true
                    }
                    Image {
                        x: shoeBox.sh.body[0]; y: shoeBox.sh.body[1]
                        width: shoeBox.sh.body[2]; height: shoeBox.sh.body[3]
                        source: shoeBox.visible ? "render/shoe_closed.png" : ""
                        smooth: true; mipmap: true
                        opacity: 1 - Math.max(shoeBox.lift, 0.35 * shoeBox.peek)
                    }
                    // nhãn giấy trên mặt trước thân hộp
                    Column {
                        readonly property var q: shoeBox.sh.text
                        x: q.cx - width / 2; y: q.cy - height / 2
                        width: q.w - 6
                        rotation: q.rot
                        spacing: -4
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter
                            text: win.tr("băng cũ", "older tapes")
                            font.family: win.handFont; font.pixelSize: 15; color: win.ink
                        }
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter
                            text: win.tr(win.boxTapes.length + " cuộn", win.boxTapes.length + (win.boxTapes.length === 1 ? " tape" : " tapes"))
                            font.family: win.handFont; font.pixelSize: 12; color: win.inkSoft
                        }
                    }
                    // nắp: render trong đúng cảnh nên lúc nằm yên khớp từng điểm ảnh với thân hộp đóng
                    Image {
                        id: lidImg
                        x: shoeBox.sh.lid[0] + 34 * shoeBox.back
                        y: shoeBox.sh.lid[1] - 5 * shoeBox.peek - 70 * shoeBox.lift + 18 * shoeBox.back
                        width: shoeBox.sh.lid[2]; height: shoeBox.sh.lid[3]
                        z: shoeBox.back > 0.5 ? -1 : 0
                        rotation: 4 * shoeBox.back
                        scale: 1 - 0.07 * shoeBox.back
                        source: shoeBox.visible ? "render/shoe_lid.png" : ""
                        smooth: true; mipmap: true
                        // nắp rời thân thì có bóng mềm đổ xuống, càng nhấc cao càng nhạt và loang
                        layer.enabled: !win.lite && (shoeBox.peek > 0 || shoeBox.lift > 0)
                        layer.effect: MultiEffect {
                            shadowEnabled: true; shadowColor: "#000000"
                            shadowOpacity: 0.5 - 0.15 * shoeBox.lift
                            shadowBlur: 0.25 + 0.5 * Math.max(shoeBox.lift, 0.3 * shoeBox.peek)
                            shadowHorizontalOffset: 3 + 7 * shoeBox.back
                            shadowVerticalOffset: 3 + 10 * shoeBox.lift - 6 * shoeBox.back
                        }
                    }
                    // linh vật ngồi trên nắp hộp giày: cẳng chân đung đưa quanh đầu gối, thỉnh thoảng chớp mắt.
                    // ngồi trong khung của nắp nên nắp hé, nhấc, dựng tựa tường thì bé đi theo (lúc nắp ra sau hộp, chân khuất sau thân hộp).
                    // ảnh tách lớp bằng make_mascot.py; số đo dưới đây lấy từ render/mascot.json (ảnh rộng 420)
                    Item {
                        x: lidImg.x; y: lidImg.y; width: lidImg.width; height: lidImg.height
                        rotation: lidImg.rotation; scale: lidImg.scale; z: lidImg.z
                    opacity: hopper.sitOp
                    visible: opacity > 0
                    Item {
                        id: mascot
                        readonly property real k: 213 / 915          // cao 213: chân buông trước thân hộp, tránh nhãn giấy
                        readonly property real seatX: 720 - shoeBox.sh.lid[0]
                        readonly property real seatY: 568 - shoeBox.sh.lid[1]   // mép trước mặt nắp
                        x: seatX - 210 * k; y: seatY - 519 * k
                        // khom lấy đà trước khi nhảy, nhún khi đáp lại lên nắp (neo ở mông)
                        transform: Scale { origin.x: 210 * mascot.k; origin.y: 519 * mascot.k; yScale: 1 - 0.08 * hopper.crouch; xScale: 1 + 0.04 * hopper.crouch }
                        width: 420 * k; height: 915 * k

                        // đung đưa: hai chân lệch nửa nhịp; nhìn chính diện nên chân đá ra trước thì cẳng ngắn lại
                        // một đồng hồ chung; mỗi chuyển động một chu kỳ riêng lệch nhau nên không bao giờ lặp khớp
                        property real t: 0
                        FrameAnimation { running: !win.lite && shoeBox.visible; onTriggered: mascot.t += frameTime }
                        readonly property real phase: t * 2 * Math.PI / 1.9
                        // chân phải chậm hơn chút và trôi nhịp, không đối xứng như soi gương
                        function legPhase(side) { return side === "l" ? phase : phase * 0.93 + Math.PI + 0.4 * Math.sin(t * 0.37); }
                        function kick(side) { return (1 + Math.sin(legPhase(side))) / 2 * (side === "l" ? 1 : 0.85); }
                        // thân: thở (co giãn dọc neo ở chỗ ngồi), ngả ngược chiều chân đá trễ một nhịp, lắc chậm, hông nhún khi đá
                        readonly property real breathe: 0.015 * Math.sin(t * 2 * Math.PI / 3.6)
                        readonly property real lean: amp * 1.1 * Math.sin(phase - 0.5) + 0.6 * Math.sin(t * 2 * Math.PI / 6.5)
                        readonly property real bob: amp * 0.5 * Math.abs(Math.sin(phase - 0.3))
                        property real amp: win.lite ? 0 : 1
                        Behavior on amp { NumberAnimation { duration: 900; easing.type: Easing.InOutSine } }
                        // lúc đung đưa lúc ngồi yên, nghỉ ngắn rồi đung tiếp, không đều như máy
                        Timer {
                            id: restTimer
                            running: !win.lite; repeat: false
                            interval: 7000
                            onTriggered: {
                                var resting = mascot.amp > 0.5;
                                mascot.amp = resting ? 0.15 : 1;
                                interval = resting ? 1800 + Math.random() * 1800 : 6000 + Math.random() * 6000;
                                start();
                            }
                        }

                        Image {
                            source: "render/mascot_seat_shadow.png"
                            x: 46 * mascot.k; y: 515 * mascot.k
                            width: 328 * mascot.k; height: 40 * mascot.k
                            opacity: 0.32
                            smooth: true
                        }

                        Item {
                            anchors.fill: parent
                            layer.enabled: !win.lite
                            layer.effect: MultiEffect {
                                shadowEnabled: true; shadowColor: "#2a1608"; shadowOpacity: 0.32
                                shadowBlur: 0.45; shadowHorizontalOffset: 3; shadowVerticalOffset: 2
                            }
                            Repeater {
                                model: [
                                    { side: "l", box: [70, 538, 191, 908], pivot: [79.5, 18], off: 0 },
                                    { side: "r", box: [191, 538, 360, 913], pivot: [70, 18], off: Math.PI }
                                ]
                                Image {
                                    readonly property real kick: mascot.kick(modelData.side) * (1 + 0.8 * shoeBox.lift)
                                    source: "render/mascot_leg_" + modelData.side + ".png"
                                    x: modelData.box[0] * mascot.k; y: modelData.box[1] * mascot.k
                                    width: (modelData.box[2] - modelData.box[0]) * mascot.k
                                    height: (modelData.box[3] - modelData.box[1]) * mascot.k
                                    smooth: true; mipmap: true
                                    transform: [
                                        Scale {
                                            origin.x: modelData.pivot[0] * mascot.k; origin.y: modelData.pivot[1] * mascot.k
                                            yScale: 1 - 0.13 * mascot.amp * kick
                                            xScale: 1 + 0.04 * mascot.amp * kick
                                        },
                                        Rotation {
                                            origin.x: modelData.pivot[0] * mascot.k; origin.y: modelData.pivot[1] * mascot.k
                                            angle: 4 * mascot.amp * Math.sin(mascot.legPhase(modelData.side) + 0.6) * (modelData.side === "l" ? 1 : -1)
                                        }
                                    ]
                                }
                            }
                            Item {
                                id: mascotUpper
                                width: 420 * mascot.k; height: 556 * mascot.k
                                // neo ở giữa chỗ ngồi: thân ngả và thở quanh mông, đùi gần trục nên đầu gối gần như đứng yên
                                transform: [
                                    Scale { origin.x: 210 * mascot.k; origin.y: 540 * mascot.k; yScale: 1 + mascot.breathe; xScale: 1 - mascot.breathe * 0.3 },
                                    Rotation { origin.x: 210 * mascot.k; origin.y: 540 * mascot.k; angle: mascot.lean },
                                    Translate { y: -mascot.bob }
                                ]
                                Image {
                                    anchors.fill: parent
                                    source: "render/mascot_body.png"
                                    smooth: true; mipmap: true
                                }
                            Image {
                                id: mascotLids
                                source: "render/mascot_face_closed.png"
                                x: 130 * mascot.k; y: 106 * mascot.k
                                width: 154 * mascot.k; height: 104 * mascot.k
                                smooth: true; mipmap: true
                                opacity: 0
                            }
                            }
                        }

                        // chớp mắt: phần lớn là chớp nhanh, đôi khi chớp hai lần, đôi khi nhắm mắt tận hưởng một lúc
                        SequentialAnimation {
                            id: blinkAnim
                            property int hold: 90
                            NumberAnimation { target: mascotLids; property: "opacity"; to: 1; duration: 70; easing.type: Easing.InQuad }
                            PauseAnimation { duration: blinkAnim.hold }
                            NumberAnimation { target: mascotLids; property: "opacity"; to: 0; duration: 150; easing.type: Easing.OutQuad }
                        }
                        SequentialAnimation {
                            id: doubleBlink
                            NumberAnimation { target: mascotLids; property: "opacity"; to: 1; duration: 60; easing.type: Easing.InQuad }
                            PauseAnimation { duration: 60 }
                            NumberAnimation { target: mascotLids; property: "opacity"; to: 0; duration: 110 }
                            PauseAnimation { duration: 120 }
                            NumberAnimation { target: mascotLids; property: "opacity"; to: 1; duration: 60; easing.type: Easing.InQuad }
                            PauseAnimation { duration: 70 }
                            NumberAnimation { target: mascotLids; property: "opacity"; to: 0; duration: 150; easing.type: Easing.OutQuad }
                        }
                        Timer {
                            running: !win.lite; repeat: true
                            interval: 3200
                            onTriggered: {
                                var r = Math.random();
                                if (r < 0.18) { blinkAnim.hold = 1300 + Math.random() * 900; blinkAnim.restart(); }
                                else if (r < 0.33) doubleBlink.restart();
                                else { blinkAnim.hold = 90; blinkAnim.restart(); }
                                interval = 2400 + Math.random() * 3600;
                            }
                        }
                    }
                    }

                    // nắp sắp mở thì bé nhảy khỏi nắp xuống đứng vịn cạnh hộp, nắp đóng hẳn rồi mới nhảy lại lên.
                    // hopP: 0 = ngồi trên nắp, 1 = đứng cạnh hộp; ở giữa là ảnh đang nhảy bay theo đường cong
                    Item {
                        id: hopper
                        anchors.fill: parent
                        readonly property bool down: win.boxOpen || win.boxPick >= 0
                        property real hopP: 0
                        // tâm hai dáng trong toạ độ tường; ảnh đứng: chân trên mặt kệ, mép tay chạm thành hộp
                        readonly property real standH: 247
                        readonly property real standW: 234 / 600 * standH
                        readonly property real standX: shoeBox.sh.body[0] + 18 - standW
                        // chân đặt trên mặt kệ (mặt gỗ trải từ y 702 ở trong ra 740 ở mép), nhích ra trước chân hộp (729)
                        readonly property real standY: 734 - standH
                        // điểm giữa ảnh nhảy lúc rời nắp và lúc đổi sang dáng đứng. Đầu ba dáng phải gần trùng chỗ đổi:
                        // dáng nhảy co chân nên lúc đổi đầu ngang đầu dáng đứng, chân còn lơ lửng, đổi sang đứng là chân duỗi chạm kệ
                        readonly property point from: Qt.point(720, 520)
                        readonly property point to: Qt.point(standX + standW / 2, standY + 8 + 90)
                        function band(v, a, b) { var x = Math.max(0, Math.min(1, (v - a) / (b - a))); return x * x * (3 - 2 * x); }
                        // đổi dáng: hoà hai ảnh trong một khoảng ngắn ở đầu và cuối cú nhảy, không bật cụt
                        readonly property real sitOp: 1 - band(hopP, 0.01, 0.08)
                        readonly property real hopOp: band(hopP, 0.0, 0.07) * (1 - band(hopP, 0.93, 1.0))
                        readonly property real standOp: band(hopP, 0.93, 1.0)
                        onDownChanged: if (down) { hopUp.stop(); hopDown.restart(); } else hopper.tryUp()
                        function tryUp() { if (!down && hopP > 0 && !hopDown.running && !hopUp.running && shoeBox.t < 0.01) hopUp.restart(); }
                        Connections { target: shoeBox; function onTChanged() { hopper.tryUp(); } }
                        // crouch: dáng ngồi khom lấy đà / nhún khi đáp; squash: dáng đứng nhún lấy đà / khi đáp
                        property real crouch: 0
                        property real squash: 0
                        readonly property int ms: win.lite ? 0 : 1
                        SequentialAnimation {
                            id: hopDown
                            NumberAnimation { target: hopper; property: "crouch"; to: 1; duration: 140 * hopper.ms; easing.type: Easing.OutQuad }
                            ParallelAnimation {
                                NumberAnimation { target: hopper; property: "crouch"; to: 0; duration: 120 * hopper.ms }
                                NumberAnimation { target: hopper; property: "hopP"; to: 1; duration: 560 * hopper.ms; easing.type: Easing.InOutQuad }
                                SequentialAnimation {
                                    PauseAnimation { duration: 470 * hopper.ms }
                                    NumberAnimation { target: hopper; property: "squash"; to: 1; duration: 90 * hopper.ms; easing.type: Easing.OutQuad }
                                }
                            }
                            NumberAnimation { target: hopper; property: "squash"; to: 0; duration: 300 * hopper.ms; easing.type: Easing.OutBack }
                        }
                        SequentialAnimation {
                            id: hopUp
                            NumberAnimation { target: hopper; property: "squash"; to: 1; duration: 140 * hopper.ms; easing.type: Easing.OutQuad }
                            ParallelAnimation {
                                NumberAnimation { target: hopper; property: "squash"; to: 0; duration: 120 * hopper.ms }
                                NumberAnimation { target: hopper; property: "hopP"; to: 0; duration: 560 * hopper.ms; easing.type: Easing.InOutQuad }
                                SequentialAnimation {
                                    PauseAnimation { duration: 470 * hopper.ms }
                                    NumberAnimation { target: hopper; property: "crouch"; to: 1; duration: 90 * hopper.ms; easing.type: Easing.OutQuad }
                                }
                            }
                            NumberAnimation { target: hopper; property: "crouch"; to: 0; duration: 300 * hopper.ms; easing.type: Easing.OutBack }
                            ScriptAction { script: hopper.tryUp() }
                        }

                        Image {
                            readonly property real h: 180      // cỡ đầu khớp dáng ngồi và dáng đứng
                            readonly property real p: hopper.hopP
                            visible: opacity > 0
                            opacity: hopper.hopOp
                            source: "render/mascot_hop.png"
                            width: 342 / 600 * h; height: h
                            x: hopper.from.x + (hopper.to.x - hopper.from.x) * p - width / 2
                            y: hopper.from.y + (hopper.to.y - hopper.from.y) * p - 70 * Math.sin(Math.PI * p) - height / 2
                            // đi xuống thì người ngả theo hướng nhảy, đi lên thì ngả ngược lại
                            rotation: (hopDown.running ? -1 : 1) * 8 * Math.sin(Math.PI * p)
                            // lúc bật lên và lúc rơi xuống người kéo dài theo hướng bay, ở đỉnh thì tròn lại
                            transform: Scale { origin.x: 0.5 * 342 / 600 * 180; origin.y: 90
                                yScale: 1 + 0.07 * Math.abs(Math.cos(Math.PI * hopper.hopP)); xScale: 1 - 0.04 * Math.abs(Math.cos(Math.PI * hopper.hopP)) }
                            smooth: true; mipmap: true
                            layer.enabled: !win.lite && visible
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#2a1608"; shadowOpacity: 0.32; shadowBlur: 0.45; shadowHorizontalOffset: 3; shadowVerticalOffset: 2 }
                        }

                        Item {
                            id: stander
                            visible: opacity > 0
                            opacity: hopper.standOp
                            x: hopper.standX; y: hopper.standY
                            width: hopper.standW; height: hopper.standH
                            readonly property real k: hopper.standH / 600
                            transform: Scale { origin.x: stander.width / 2; origin.y: stander.height
                                yScale: 1 - 0.08 * hopper.squash + mascot.breathe; xScale: 1 + 0.05 * hopper.squash }
                            Image {
                                // bóng dưới chân trên mặt kệ
                                source: "render/mascot_seat_shadow.png"
                                x: -6; y: parent.height - 9
                                width: parent.width + 6; height: 14
                                opacity: 0.3
                            }
                            Item {
                                anchors.fill: parent
                                layer.enabled: !win.lite && stander.visible
                                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#2a1608"; shadowOpacity: 0.32; shadowBlur: 0.45; shadowHorizontalOffset: 3; shadowVerticalOffset: 2 }
                                Image { anchors.fill: parent; source: "render/mascot_stand.png"; smooth: true; mipmap: true }
                                // chớp mắt chung nhịp với lúc ngồi
                                Image {
                                    source: "render/mascot_stand_closed.png"
                                    x: 60 * stander.k; y: 52 * stander.k
                                    width: 81 * stander.k; height: 72 * stander.k
                                    smooth: true; mipmap: true
                                    opacity: mascotLids.opacity
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: shoeArea
                        x: shoeBox.sh.lid[0]; y: shoeBox.sh.lid[1]
                        width: shoeBox.sh.lid[2]; height: shoeBox.rimY0 - shoeBox.sh.lid[1] + 150
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (win.mode === "shelf") { win.cardAway = false; win.boxOpen = !win.boxOpen; }
                    }
                    readonly property real rimY0: sh.rimY
                }

                // cuộn bị đổi chỗ: nhích khỏi ô, bay cong lên rồi rơi vào miệng hộp giày, nhỏ và mờ dần
                Item {
                    id: leaver
                    readonly property var c: win.lay.wall.cases[win.leaveSlot]
                    readonly property real p: win.leaveP
                    readonly property real x0: c.cut[0] + c.cut[2] / 2
                    readonly property real y0: c.cut[1] + c.cut[3] / 2 + 6
                    readonly property real x1: shoeBox.midX
                    readonly property real y1: shoeBox.rimY0 + 50
                    visible: win.leaveTape !== null
                    x: x0 + (x1 - x0) * p - width / 2
                    y: y0 + (y1 - y0) * p - 90 * Math.sin(Math.PI * Math.min(1, p * 1.1)) - height / 2
                    width: c.cut[2]; height: c.cut[3]
                    rotation: 14 * p
                    scale: 1 - 0.14 * p
                    opacity: 1 - Math.max(0, (p - 0.7) / 0.3)
                    CaseCut {
                        anchors.fill: parent
                        idx: win.leaveSlot
                        art: win.leaveTape ? win.leaveTape.art : 0
                        title: win.leaveTape ? (win.locale === "vi" ? win.leaveTape.titleVi : win.leaveTape.titleEn) : ""
                        who: win.leaveTape ? win.leaveTape.sender : ""
                    }
                }

                // hộp đang cầm trên tay khi kéo: nhấc khỏi kệ, nghiêng nhẹ, bóng rơi xa hơn
                // hộp đang hạ xuống ô: bóng chân hộp đậm dần lên đúng lúc bóng dưới tay thu lại
                Image {
                    readonly property var c: win.lay.wall.cases[Math.max(0, win.settleSlot)]
                    visible: win.settling && !win.settleBox && win.settleIdx >= 0
                    x: c.slot[0]; y: c.slot[1]; width: c.slot[2]; height: c.slot[3]
                    source: visible ? "render/soft/shadow" + Math.max(0, win.settleSlot) + ".png" : ""
                    opacity: 1 - win.lift
                    smooth: true
                }
                Item {
                    id: dragGhost
                    readonly property bool live: win.dragKind !== ""
                    readonly property var t: live ? win.dragTape : win.settleTape
                    readonly property int slot: live ? (win.dragKind === "shelf" ? win.dragIdx : 2) : win.settleSlot
                    readonly property var c: win.lay.wall.cases[Math.max(0, slot)]
                    visible: (live || win.settling) && t !== null
                    x: (live ? win.dragX : win.gX) - c.cut[2] / 2; y: (live ? win.dragY : win.gY) - c.cut[3] * 0.42
                    width: c.cut[2]; height: c.cut[3]
                    property real tilt: win.dropBox ? 8 : -3
                    Behavior on tilt { NumberAnimation { duration: win.lite ? 0 : 160; easing.type: Easing.OutCubic } }
                    rotation: live ? tilt : win.gRot
                    scale: live ? 1.06 : win.gScale
                    opacity: live ? 1 : win.gOp
                    CaseCut {
                        anchors.fill: parent
                        idx: Math.max(0, dragGhost.slot)
                        art: dragGhost.t ? dragGhost.t.art : 0
                        title: dragGhost.t ? (win.locale === "vi" ? dragGhost.t.titleVi : dragGhost.t.titleEn) : ""
                        who: dragGhost.t ? dragGhost.t.sender : ""
                        layer.enabled: !win.lite
                        layer.effect: MultiEffect {
                            shadowEnabled: true; shadowColor: "#000000"; shadowOpacity: 0.45 * win.lift
                            shadowBlur: 0.25 + 0.45 * win.lift
                            shadowHorizontalOffset: 8 * win.lift; shadowVerticalOffset: 14 * win.lift
                        }
                    }
                    Text {
                        visible: win.dragHint !== "" && dragGhost.live
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: -30
                        rotation: 3
                        text: win.dragHint
                        font.family: win.handFont; font.pixelSize: 16
                        color: win.ink
                        style: Text.Outline; styleColor: Qt.rgba(0.95, 0.91, 0.83, 0.85)
                    }
                }
            }

            // ======== MẶT BÀN ========
            Item {
                id: deskBase
                y: 780
                width: 1000; height: 780
                Image { anchors.fill: parent; source: "render/desk_bg.png"; smooth: true; mipmap: true }

                // hộp băng mở dở: bấm vào thì gấp hộp, cất băng về kệ
                Image {
                    id: openCase
                    readonly property var r: win.lay.desk.caseRect
                    x: r[0]; y: r[1]; width: r[2]; height: r[3]
                    source: "render/desk_case.png"
                    smooth: true; mipmap: true
                    opacity: win.deskIn
                    visible: opacity > 0
                }
                // rê chuột: đèn hắt sáng lên đúng hình hộp (ảnh chỉ riêng hộp), không phải khung chữ nhật
                Image {
                    readonly property var r: win.lay.desk.caseRect
                    x: r[0]; y: r[1]; width: r[2]; height: r[3]
                    source: "render/case_desk_hi.png"
                    smooth: true; mipmap: true
                    opacity: caseArea.containsMouse ? 0.13 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 220; easing.type: Easing.OutQuint } }
                    // chỉ lấy hình bóng của hộp làm mặt nạ, phủ một lớp ánh đèn ấm
                    layer.enabled: visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: "#fff1d8"; brightness: 0.6 }
                }
                MouseArea {
                    id: caseArea
                    x: 0; y: 0; width: 470; height: 430
                    enabled: win.mode === "listen" && !win.reading && win.fly >= 1
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.backToShelf()
                }

                // J-card mở phẳng: bạn gửi viết danh sách bài, mình đánh dấu bằng bút chì
                Image {
                    readonly property var r: win.lay.desk.jcardRect
                    x: r[0]; y: r[1]; width: r[2]; height: r[3]
                    source: "render/jcard_" + win.artIdx + ".png"
                    smooth: true; mipmap: true
                    opacity: win.deskIn
                    visible: opacity > 0
                }
                JCardText { opacity: win.deskIn; visible: opacity > 0 }
            }

            // ======== CUỘN BĂNG ĐANG BAY: hộp trên kệ hoá thành băng nằm trên bàn ========
            Item {
                id: flyer
                readonly property int i: win.artIdx                     // ảnh băng, nhãn, J-card
                readonly property int slot: win.boxPick >= 0 ? 2 : Math.max(0, win.flyIdx)   // ô kệ lúc cất cánh
                readonly property bool fromBox: win.boxPick >= 0
                readonly property var c: win.lay.wall.cases[slot]
                readonly property real p: win.fly
                // hộp trên kệ cao 10.9 cm ở 18 px/cm; băng trên bàn rộng 10.2 cm ở ppc của bàn
                readonly property real k: 10.2 * win.lay.desk.ppc / (10.9 * win.lay.wall.ppc)
                function clamp01(v) { return Math.max(0, Math.min(1, v)); }
                function ease(t) { return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; }
                readonly property real lift: 1 - Math.pow(1 - clamp01(p / 0.25), 3)
                readonly property real b: ease(clamp01((p - 0.18) / 0.82))
                // cuộn trong hộp giày: bắt đầu từ miệng hộp
                readonly property real sx: fromBox ? shoeBox.midX : c.cut[0] + c.cut[2] / 2
                readonly property real sy: fromBox ? shoeBox.rimY0 - c.cut[3] / 2 + 20 : c.cut[1] + c.cut[3] / 2 - 10
                readonly property real ex: win.deskBody[0]
                readonly property real ey: 780 + win.deskBody[1]
                readonly property real mix: clamp01((p - 0.42) / 0.28)
                property real readScale: win.reading ? 0.94 : 1
                Behavior on readScale { NumberAnimation { duration: win.lite ? 0 : 600; easing.type: Easing.OutCubic } }

                visible: win.flyIdx >= 0
                x: sx + (ex - sx) * b
                y: sy + (ey - sy) * b - 46 * lift * (1 - b)
                rotation: -90 * ease(clamp01((p - 0.22) / 0.6))
                scale: (1 / k + (1 - 1 / k) * b) * readScale

                // hộp nhựa nhìn từ gáy, phóng to K lần để lúc đầu khớp đúng ô kệ
                CaseCut {
                    width: flyer.c.cut[2] * flyer.k; height: flyer.c.cut[3] * flyer.k
                    x: -width / 2; y: -height / 2
                    // cuộn của hộp giày: hiện dần khi nhô khỏi miệng hộp, mờ dần khi chui vào lại
                    opacity: (1 - flyer.mix) * (flyer.fromBox ? flyer.clamp01(flyer.p / 0.12) : 1)
                    visible: opacity > 0
                    idx: flyer.slot
                    art: flyer.i
                    title: win.tapeTitle
                    who: win.sender
                    kind: win.shelfRev >= 0 && !flyer.fromBox ? win.caseKind(flyer.slot) : ""
                }

                // băng nằm ngang trên bàn; quay ngược lại 90 độ để cuối cùng thẳng
                Item {
                    rotation: 90
                    opacity: flyer.mix
                    visible: opacity > 0
                    Item {
                        id: tapeSprite
                        readonly property var r: win.lay.desk.rect
                        x: -(win.deskBody[0] - r[0]); y: -(win.deskBody[1] - r[1])
                        width: r[2] - r[0]; height: r[3] - r[1]
                        Image {
                            anchors.fill: parent
                            source: "render/cassette_" + flyer.i + ".png"
                            smooth: true; mipmap: true
                        }
                        // khối băng nâu sau cửa sổ: ảnh khối băng (ánh sáng đứng yên) co theo bán kính,
                        // lớp vân quấn và bụi quay theo trục; cắt theo khung cửa sổ hình sân vận động
                        Item {
                            id: packLayer
                            anchors.fill: parent
                            readonly property var w: win.lay.desk.window
                            Repeater {
                                model: win.lay.desk.hubs
                                Item {
                                    readonly property real rCm: index === 0 ? win.packL : win.packR
                                    readonly property real k: rCm * win.lay.desk.ppc / win.lay.desk.packR
                                    readonly property real side: win.lay.desk.packRect[2] * k
                                    x: modelData[0] - tapeSprite.r[0] - side / 2
                                    y: modelData[1] - tapeSprite.r[1] - side / 2
                                    width: side; height: side
                                    Image { anchors.fill: parent; source: "render/pack.png"; smooth: true; mipmap: true }
                                    Image {
                                        anchors.fill: parent
                                        source: "render/pack_grain.png"
                                        smooth: true; mipmap: true
                                        rotation: index === 0 ? win.hubAngleL : win.hubAngleR
                                    }
                                }
                            }
                            // kính khói phủ lên khối băng
                            Rectangle { anchors.fill: parent; color: "#1a1208"; opacity: 0.12 }
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: packMask
                                maskThresholdMin: 0.5; maskSpreadAtMin: 0.2
                            }
                        }
                        Item {
                            id: packMask
                            anchors.fill: parent
                            visible: false
                            layer.enabled: true
                            Rectangle {
                                readonly property var w: win.lay.desk.window
                                x: w.cx - tapeSprite.r[0] - w.w / 2; y: w.cy - tapeSprite.r[1] - w.h / 2
                                width: w.w; height: w.h; radius: w.h / 2
                                antialiasing: true
                            }
                        }
                        // hai trục quay: ảnh trục tách riêng đè lên đúng chỗ
                        Repeater {
                            model: win.lay.desk.hubs
                            Image {
                                readonly property real hw: win.lay.desk.hubRect[2]
                                x: modelData[0] - tapeSprite.r[0] - hw / 2
                                y: modelData[1] - tapeSprite.r[1] - hw / 2
                                width: hw; height: hw
                                source: "render/hub.png"
                                smooth: true
                                rotation: index === 0 ? win.hubAngleL : win.hubAngleR
                            }
                        }
                        // chữ viết tay trên nhãn
                        Item {
                            readonly property var t: win.lay.desk.tapes[flyer.i]
                            width: t.labelW; height: t.labelH
                            x: t.labelCenter[0] - tapeSprite.r[0] - width / 2
                            y: t.labelCenter[1] - tapeSprite.r[1] - height / 2
                            rotation: t.labelRot
                            Item {
                            // chữ dàn cho nhãn 630 px (70 px/cm), co theo ppc của bàn
                            width: 630; height: 308
                            scale: win.lay.desk.ppc / 70
                            transformOrigin: Item.TopLeft
                            Text {
                                x: 78; y: 6; width: 520
                                text: win.tapeTitle
                                elide: Text.ElideRight
                                font.family: win.handFont; font.pixelSize: 32
                                color: win.ink
                            }
                            Text {
                                x: 82; y: 56; width: 500
                                text: win.tr("từ ", "from ") + win.sender + "  ·  12/2026"
                                elide: Text.ElideRight
                                font.family: win.handFont; font.pixelSize: 19
                                color: win.inkSoft
                            }
                            }
                        }
                        // bấm vào băng: dừng hoặc chạy tiếp (không cất về kệ)
                        MouseArea {
                            width: 10.2 * win.lay.desk.ppc; height: 6.35 * win.lay.desk.ppc
                            x: win.deskBody[0] - tapeSprite.r[0] - width / 2; y: win.deskBody[1] - tapeSprite.r[1] - height / 2
                            enabled: win.fly >= 1 && !win.reading
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (win.finished) win.restart();
                                else win.playing = !win.playing;
                            }
                        }
                    }
                }
            }

            // ======== PHẦN NỔI TRÊN BÀN: ghim, lời nhắn, điều khiển ========
            Item {
                id: deskTop
                y: 780
                width: 1000; height: 780

                // dòng ghim tại một giây: giấy note dán vội, nhạc vẫn chạy
                Item {
                    id: pin
                    width: pinText.implicitWidth + 44
                    height: 56
                    x: Math.min(win.lay.desk.jcard.cx - width / 2, 1000 - 24 - width)
                    y: 64
                    rotation: 3.5
                    opacity: win.showPinned ? 1 : 0
                    scale: win.showPinned ? 1 : 0.92
                    Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 420; easing.type: Easing.OutExpo } }
                    Behavior on scale { NumberAnimation { duration: win.lite ? 0 : 520; easing.type: Easing.OutExpo } }
                    Item {
                        anchors.fill: parent
                        layer.enabled: !win.lite
                        layer.effect: MultiEffect {
                            shadowEnabled: true; shadowOpacity: 0.4; shadowBlur: 0.15
                            shadowHorizontalOffset: 1; shadowVerticalOffset: 2
                        }
                        Image { anchors.fill: parent; source: "tex/sticky_y.png"; fillMode: Image.Stretch }
                        Text {
                            id: pinText
                            anchors.centerIn: parent
                            text: win.tr(win.pinned.vi, win.pinned.en)
                            font.family: win.handFont; font.pixelSize: 23
                            color: win.ink
                        }
                    }
                    TapePiece { width: 96; height: 30; anchors.horizontalCenter: parent.horizontalCenter; y: -15; rotation: -4; src: "tape_b.png" }
                }

                // đèn dịu xuống trên bàn khi đọc
                Rectangle {
                    anchors.fill: parent
                    color: "#000000"
                    opacity: win.reading ? 0.5 : 0
                    Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 500; easing.type: Easing.OutCubic } }
                }

                // ---- bìa gấp J-card: lời nhắn, mở từng nếp, dài thì nhiều nếp ----
                Item {
                    id: card
                    readonly property int words: win.noteText.trim() === "" ? 0 : win.noteText.trim().split(/\s+/).length
                    readonly property real fontPx: words <= 24 ? 27 : 19
                    readonly property real rowH: Math.round(fontPx * 1.45)
                    readonly property real panelW: words <= 24 ? 300 : 236
                    readonly property real padX: 22
                    readonly property real padTop: 30
                    readonly property real textW: panelW - padX * 2
                    readonly property int fullRows: Math.floor((420 - padTop - 48) / rowH)
                    readonly property int lines: Math.max(1, measure.lineCount)
                    readonly property int panels: Math.max(1, Math.min(4, Math.ceil(lines / fullRows)))
                    readonly property int rowsPer: panels === 1 ? lines : fullRows
                    readonly property real panelH: panels === 1 ? Math.max(190, lines * rowH + padTop + 58) : 420
                    property real unfold: 0           // 0 = chỉ nếp đầu; panels-1 = mở hết
                    readonly property real visibleW: panelW * (1 + unfold)

                    width: parent.width; height: parent.height
                    visible: opacity > 0
                    opacity: win.reading ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 380 } }

                    Text {
                        id: measure
                        visible: false
                        width: card.textW
                        text: win.noteText
                        wrapMode: Text.WordWrap
                        font.family: win.handFont; font.pixelSize: card.fontPx
                        lineHeightMode: Text.FixedHeight; lineHeight: card.rowH
                    }

                    // tờ bìa trượt lên từ hộp băng rồi mở dần
                    Item {
                        id: cardBody
                        x: (card.width - card.visibleW) / 2
                        y: (card.height - card.panelH) / 2 - 20 + (win.reading ? 0 : 160)
                        rotation: win.reading ? -1.2 : 4
                        width: card.panelW * card.panels; height: card.panelH
                        Behavior on y { NumberAnimation { duration: win.lite ? 0 : 620; easing.type: Easing.OutCubic } }
                        Behavior on rotation { NumberAnimation { duration: win.lite ? 0 : 620; easing.type: Easing.OutCubic } }

                        // bóng chung, chỉ dưới phần đã mở
                        Rectangle {
                            x: 10; y: 14; width: card.visibleW; height: card.panelH
                            color: "#000000"; opacity: 0.55
                            layer.enabled: !win.lite
                            layer.effect: MultiEffect { blurEnabled: true; blur: 0.8; blurMax: 30 }
                        }

                        JPanel {
                            idx: 0
                            JPanel {
                                idx: 1; x: card.panelW
                                JPanel {
                                    idx: 2; x: card.panelW
                                    JPanel { idx: 3; x: card.panelW }
                                }
                            }
                        }
                    }

                    SequentialAnimation {
                        id: unfoldAnim
                        PauseAnimation { duration: win.lite ? 0 : 520 }
                        NumberAnimation {
                            target: card; property: "unfold"
                            from: 0; to: card.panels - 1
                            duration: win.lite ? 0 : 520 * Math.max(1, card.panels - 1)
                            easing.type: Easing.InOutCubic
                        }
                    }
                    Connections {
                        target: win
                        function onReadingChanged() {
                            if (win.reading) { card.unfold = 0; unfoldAnim.restart(); }
                        }
                        function onNoteKeyChanged() {
                            if (win.reading) { card.unfold = 0; unfoldAnim.restart(); }
                        }
                    }

                    // ai kẹp lời nhắn, sau bài nào: viết tay trên mặt bàn tối
                    Text {
                        x: (card.width - width) / 2
                        y: cardBody.y - 50
                        width: 640
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: win.tr(win.sender + " kẹp lời nhắn này sau bài " + (win.trackIdx + 1),
                                     win.sender + " tucked this note in after song " + (win.trackIdx + 1))
                        font.family: win.handFont; font.pixelSize: 22
                        color: Qt.rgba(0.95, 0.9, 0.82, 0.72)
                    }

                    // gấp lại và nghe tiếp: một dòng viết tay, không phải nút
                    Item {
                        width: foldText.implicitWidth; height: foldText.implicitHeight + 8
                        x: (card.width - width) / 2
                        y: Math.min(card.height - height - 20, cardBody.y + card.panelH + 34)
                        Text {
                            id: foldText
                            text: win.tr("gấp lại, nghe tiếp", "fold it, keep listening")
                            font.family: win.handFont; font.pixelSize: 28
                            color: foldArea.containsMouse ? "#fff6e6" : Qt.rgba(0.95, 0.9, 0.82, 0.88)
                        }
                        Rectangle {
                            y: foldText.height - 3
                            width: foldText.width * (foldArea.containsMouse ? 1 : 0.82); height: 2; radius: 1
                            rotation: -1
                            color: foldText.color; opacity: 0.7
                            Behavior on width { NumberAnimation { duration: win.lite ? 0 : 220; easing.type: Easing.OutCubic } }
                        }
                        MouseArea {
                            id: foldArea
                            anchors.fill: parent; anchors.margins: -12
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.continueAfterNote()
                        }
                    }
                }
            }

            // ======== BÀN THU BĂNG: cùng mặt bàn, đồ thật render Blender, chữ viết tay đè bằng QML ========
            Item {
                id: recDesk
                y: 780
                width: 1000; height: 780
                visible: win.recShown
                readonly property var rr: win.rec
                // gửi đi: băng và bìa trượt vào hộp
                property real away: win.recSent === "" ? 0 : 1
                Behavior on away { NumberAnimation { duration: win.lite ? 0 : 900; easing.type: Easing.InOutCubic } }

                Image { anchors.fill: parent; source: "render/desk_bg.png"; smooth: true; mipmap: true }
                Image {
                    readonly property var r: win.lay.desk.caseRect
                    x: r[0]; y: r[1]; width: r[2]; height: r[3]
                    source: "render/desk_case.png"; smooth: true; mipmap: true
                }
                Image {
                    readonly property var r: win.lay.desk.caseRect
                    x: r[0]; y: r[1]; width: r[2]; height: r[3]
                    source: "render/case_desk_hi.png"; smooth: true; mipmap: true
                    opacity: recCaseArea.containsMouse && win.recBlock === "" ? 0.13 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 220; easing.type: Easing.OutQuint } }
                    layer.enabled: visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: "#fff1d8"; brightness: 0.6 }
                }

                // tập giấy note: nguồn của tờ ghim
                Image {
                    readonly property var p: recDesk.rr.pad
                    x: p.rest[0] - p.mid[0]; y: p.rest[1] - p.mid[1]
                    width: p.rect[2]; height: p.rect[3]
                    source: "render/rec_pad.png"; smooth: true; mipmap: true
                }

                // ---- băng trắng, nhãn viết tên và người nhận ----
                Item {
                    id: recTape
                    readonly property var r: recDesk.rr.cassRect
                    readonly property var lb: recDesk.rr.label
                    anchors.fill: parent
                    opacity: 1 - recDesk.away
                    transform: Translate { x: -120 * recDesk.away; y: -330 * recDesk.away }
                    Image {
                        x: recTape.r[0]; y: recTape.r[1]; width: recTape.r[2]; height: recTape.r[3]
                        source: "render/rec_cassette.png"; smooth: true; mipmap: true
                    }
                    Item {
                        x: recTape.lb.cx - width / 2; y: recTape.lb.cy - height / 2
                        width: recTape.lb.w; height: recTape.lb.h
                        rotation: recTape.lb.rot
                        // dòng 1 (đáy 34 px): tên băng, chép theo gáy bìa
                        Text {
                            x: 52; y: 34 - height + 4; width: parent.width - 100
                            text: win.recName.trim() !== "" ? win.recName : win.recTitle
                            elide: Text.ElideRight
                            font.family: win.handFont; font.pixelSize: 21
                            color: win.recName.trim() !== "" ? win.ink : Qt.rgba(0.13, 0.19, 0.42, 0.42)
                        }
                        // dòng 2 (đáy 56 px): tặng ai; bấm để chọn 1 hoặc nhiều bạn (có gạch chân mờ & icon bút báo bấm được)
                        Item {
                            id: toRow
                            x: 54; y: 56 - toText.height + 4
                            width: parent.width - 108; height: toText.height
                            Row {
                                spacing: 5
                                Text {
                                    id: toText
                                    width: Math.min(implicitWidth, toRow.width - 18)
                                    text: win.recTo.length ? win.tr("tặng ", "for ") + win.recToText : win.tr("tặng ai đây?", "who is it for?")
                                    elide: Text.ElideRight
                                    font.family: win.handFont; font.pixelSize: 15
                                    color: win.recTo.length ? win.ink : win.rust
                                }
                                Shape {
                                    width: 11; height: 11
                                    anchors.verticalCenter: toText.verticalCenter
                                    anchors.verticalCenterOffset: 1
                                    opacity: toArea.containsMouse ? 0.95 : 0.55
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        strokeColor: win.recTo.length ? win.ink : win.rust
                                        strokeWidth: 1.3; fillColor: "transparent"
                                        capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                        startX: 1.5; startY: 9.5
                                        PathLine { x: 3.4; y: 7.6 }
                                        PathLine { x: 8.4; y: 2.6 }
                                        PathLine { x: 9.5; y: 3.7 }
                                        PathLine { x: 4.5; y: 8.7 }
                                        PathLine { x: 1.5; y: 9.5 }
                                    }
                                }
                            }
                            Rectangle {
                                x: 0; y: toText.height - 4
                                width: Math.min(toText.implicitWidth + 16, toRow.width)
                                height: 1
                                color: toArea.containsMouse
                                    ? (win.recTo.length ? win.ink : win.rust)
                                    : Qt.rgba(0.13, 0.19, 0.42, win.recTo.length ? 0.28 : 0.5)
                            }
                            MouseArea {
                                id: toArea
                                anchors.fill: parent; anchors.margins: -6
                                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { win.recFriendQuery = ""; win.recPanel = win.recPanel === "friends" ? "" : "friends"; }
                            }
                        }
                    }
                }

                // ---- bìa trắng mở phẳng ----
                Item {
                    id: recCard
                    readonly property var q: recDesk.rr.jcard
                    anchors.fill: parent
                    opacity: 1 - recDesk.away
                    transform: Translate { x: -520 * recDesk.away; y: -60 * recDesk.away }
                    Image {
                        readonly property var r: recDesk.rr.jcardRect
                        x: r[0]; y: r[1]; width: r[2]; height: r[3]
                        source: "render/rec_jcard_" + win.locale + ".png"; smooth: true; mipmap: true
                    }
                    Item {
                        id: jcFace
                        x: recCard.q.cx - width / 2; y: recCard.q.cy - height / 2
                        width: recCard.q.w; height: recCard.q.h
                        rotation: recCard.q.rot
                        readonly property real cm: 46

                        // nắp trên: ngày thu và tổng thời lượng mỗi mặt, đánh dấu STEREO
                        Repeater {
                            model: 2
                            Item {
                                readonly property real x0: modelData * 5.05 * jcFace.cm
                                readonly property real secs: modelData === 0 ? win.recSides.a : win.recSides.b
                                visible: secs > 0
                                Text {
                                    x: parent.x0 + 1.38 * jcFace.cm; y: 0.38 * jcFace.cm - height / 2 - 1
                                    text: Qt.formatDate(new Date(), "dd")
                                    font.family: win.handFont; font.pixelSize: 12; color: win.ink
                                }
                                Text {
                                    x: parent.x0 + 1.93 * jcFace.cm; y: 0.38 * jcFace.cm - height / 2 - 1
                                    text: Qt.formatDate(new Date(), "MM")
                                    font.family: win.handFont; font.pixelSize: 12; color: win.ink
                                }
                                Text {
                                    x: parent.x0 + 2.36 * jcFace.cm; y: 0.38 * jcFace.cm - height / 2 - 1
                                    text: Qt.formatDate(new Date(), "yy")
                                    font.family: win.handFont; font.pixelSize: 12; color: win.ink
                                }
                                Text {
                                    x: parent.x0 + 1.4 * jcFace.cm; y: 0.66 * jcFace.cm - height / 2 - 1
                                    text: win.fmt(parent.secs)
                                    font.family: win.handFont; font.pixelSize: 12; color: win.ink
                                }
                                // dấu tích bút bi vào ô STEREO
                                Shape {
                                    x: parent.x0 + 2.8 * jcFace.cm; y: 0.69 * jcFace.cm - 9
                                    width: 14; height: 12
                                    ShapePath {
                                        strokeColor: win.ink; strokeWidth: 1.6; fillColor: "transparent"
                                        capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                        startX: 1; startY: 6
                                        PathLine { x: 5; y: 11 }
                                        PathLine { x: 14; y: 0 }
                                    }
                                }
                            }
                        }

                        // gáy: tên cuộn băng, viết tay giữa chữ C60 và logo
                        Item {
                            x: 1.95 * jcFace.cm; y: 1.1 * jcFace.cm
                            width: 5.7 * jcFace.cm; height: 1.1 * jcFace.cm
                            TextInput {
                                id: nameIn
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                horizontalAlignment: TextInput.AlignHCenter
                                text: win.recName
                                maximumLength: 40
                                onTextEdited: win.recName = text
                                font.family: win.handFont; font.pixelSize: 23
                                color: win.ink
                                selectByMouse: true
                                clip: true
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: nameIn.text === "" && nameIn.displayText === "" && !nameIn.inputMethodComposing && !nameIn.activeFocus
                                text: win.tr("đặt tên cho cuộn băng", "name this tape")
                                font.family: win.handFont; font.pixelSize: 18
                                color: Qt.rgba(0.17, 0.13, 0.1, 0.45)
                            }
                            Rectangle {
                                visible: nameIn.activeFocus
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height - 6; width: Math.max(80, nameIn.contentWidth + 20); height: 1.4
                                color: Qt.rgba(0.17, 0.13, 0.1, 0.4)
                            }
                        }

                        // danh sách bài viết tay: mặt A cột trái, mặt B cột phải
                        Repeater {
                            model: recList
                            Item {
                                id: songRow
                                readonly property var at: (win.recSides.list[index] || { side: 0, row: 0 })
                                readonly property bool writing: index >= 0 && index === win.recInkIdx
                                readonly property bool trimmed: win.isTrimmed(model)
                                readonly property bool rowHot: !writing && win.recSent === "" && win.recPanel === ""
                                                               && (songArea.containsMouse || actClipMa.containsMouse || actLetterMa.containsMouse || actPinMa.containsMouse || actDelMa.containsMouse || win.recHoverRow === index)
                                x: win.colX(at.side); y: win.rowBase(at.row) - height
                                width: win.colW; height: win.recPitch
                                Behavior on x { enabled: !songRow.writing; NumberAnimation { duration: win.lite ? 0 : 380; easing.type: Easing.OutCubic } }
                                Behavior on y { enabled: !songRow.writing; NumberAnimation { duration: win.lite ? 0 : 380; easing.type: Easing.OutCubic } }
                                // phần đã viết: cắt theo ngòi bút
                                Item {
                                    id: inkClip
                                    width: parent.width
                                    height: parent.height + 12; y: -4
                                    Row {
                                        id: rowLine
                                        y: 4
                                        // đang viết: chữ thật ẩn, inkPaper vẽ phần ngòi đã đi qua
                                        opacity: songRow.writing ? 0 : 1
                                        spacing: 4
                                        Text {
                                            id: numTxt
                                            anchors.bottom: parent.bottom
                                            text: (index + 1) + "."
                                            font.family: win.handFont; font.pixelSize: 13; color: win.ink
                                        }
                                        Text {
                                            id: songTtl
                                            text: model.title
                                            width: Math.min(implicitWidth, songRow.width - (songRow.rowHot ? 92 : (songRow.trimmed ? 68 : 54)))
                                            elide: Text.ElideRight
                                            font.family: win.handFont; font.pixelSize: 15
                                            font.underline: songRow.rowHot
                                            color: win.ink
                                        }
                                    }
                                    Text {
                                        anchors.right: parent.right; anchors.rightMargin: 3
                                        y: 9
                                        visible: (!songRow.writing || win.recInk > 0.98) && !songRow.rowHot
                                        width: songRow.width
                                        horizontalAlignment: Text.AlignRight
                                        text: songRow.trimmed
                                            ? (win.fmt(model.clipStart) + "–" + win.fmt(model.clipEnd))
                                            : win.fmt(model.dur)
                                        font.family: win.handFont; font.pixelSize: songRow.trimmed ? 10 : 11
                                        color: songRow.trimmed ? win.ink : win.inkSoft
                                    }
                                }
                                onWritingChanged: if (writing) { win.recInkW = rowLine.implicitWidth; recProbe.measure(index + 1, model.title, numTxt.y + numTxt.baselineOffset, songTtl.x, songTtl.y + songTtl.baselineOffset); }
                                // phần đã viết: tô dày quanh xương nét làm đường cắt rồi đổ chữ thật vào trong, chỉ lộ chỗ ngòi đã qua.
                                // Canvas ở Qt này nhân nét vẽ theo tỉ lệ màn nhưng bộ đệm chỉ to bằng kích thước logic:
                                // cho canvas to gấp tỉ lệ màn rồi thu lại bằng scale, mỗi điểm ảnh bộ đệm trùng một điểm ảnh thật
                                Canvas {
                                    id: inkPaper
                                    readonly property real dpr: Screen.devicePixelRatio
                                    visible: songRow.writing && win.recProf !== null
                                    y: inkClip.y
                                    width: inkClip.width * dpr; height: inkClip.height * dpr
                                    scale: 1 / dpr; transformOrigin: Item.TopLeft
                                    readonly property real t: songRow.writing ? win.recT : -1
                                    onTChanged: if (songRow.writing) requestPaint()
                                    onPaint: {
                                        var c = getContext("2d");
                                        c.reset();
                                        c.clearRect(0, 0, width, height);
                                        if (!win.recProf) return;
                                        c.scale(dpr, dpr);
                                        HW.clipPath(c, win.recProf, t, 0, 4);
                                        c.fillStyle = win.ink;
                                        c.font = "13px '" + win.handFont + "'";
                                        c.fillText((index + 1) + ".", 0, 4 + numTxt.y + numTxt.baselineOffset);
                                        c.font = "15px '" + win.handFont + "'";
                                        c.fillText(model.title, songTtl.x, 4 + songTtl.y + songTtl.baselineOffset);
                                    }
                                }
                                // bài chưa có bản online: gạch dưới lượn bằng bút chì đỏ
                                Shape {
                                    visible: !model.yt && !songRow.writing
                                    x: 18; y: parent.height - 1
                                    width: songTtl.width; height: 5
                                    ShapePath {
                                        strokeColor: Qt.rgba(0.7, 0.3, 0.2, 0.85); strokeWidth: 1.3; fillColor: "transparent"
                                        startX: 0; startY: 2
                                        PathQuad { x: songTtl.width * 0.25; y: 2; controlX: songTtl.width * 0.125; controlY: -1 }
                                        PathQuad { x: songTtl.width * 0.5; y: 2; controlX: songTtl.width * 0.375; controlY: 5 }
                                        PathQuad { x: songTtl.width * 0.75; y: 2; controlX: songTtl.width * 0.625; controlY: -1 }
                                        PathQuad { x: songTtl.width; y: 2; controlX: songTtl.width * 0.875; controlY: 5 }
                                    }
                                }
                                // kẹp thư sau bài: kẹp giấy thép ở lề trái
                                Shape {
                                    visible: model.letter !== ""
                                    x: -11; y: -6
                                    width: 9; height: 24
                                    ShapePath {
                                        strokeColor: Qt.rgba(0.55, 0.55, 0.56, 1); strokeWidth: 1.5; fillColor: "transparent"
                                        capStyle: ShapePath.RoundCap
                                        startX: 6; startY: 16
                                        PathLine { x: 6; y: 4 }
                                        PathArc { x: 2; y: 4; radiusX: 2; radiusY: 2 }
                                        PathLine { x: 2; y: 20 }
                                        PathArc { x: 8; y: 20; radiusX: 3; radiusY: 3; direction: PathArc.Counterclockwise }
                                        PathLine { x: 8; y: 2 }
                                    }
                                }
                                // ghim một giây: mẩu giấy note vàng dán chờm mép dòng
                                Item {
                                    visible: model.pinAt >= 0 && !songRow.rowHot
                                    x: parent.width - 86; y: 5
                                    width: 36; height: 19
                                    rotation: -4
                                    Image { anchors.fill: parent; source: "tex/sticky_y.png"; fillMode: Image.Stretch }
                                    Text {
                                        anchors.centerIn: parent
                                        text: win.fmt(model.pinAt)
                                        font.family: win.handFont; font.pixelSize: 10; color: win.ink
                                    }
                                }
                                MouseArea {
                                    id: songArea
                                    anchors.fill: parent
                                    enabled: !songRow.writing && win.recSent === ""
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onContainsMouseChanged: {
                                        if (containsMouse) { win.recHoverRow = index; win.recHoverAct = "row"; }
                                        else if (win.recHoverRow === index && win.recHoverAct === "row") { win.recHoverRow = -1; win.recHoverAct = ""; }
                                    }
                                    onClicked: { win.recSel = index; win.recPanel = "song"; }
                                }
                                // biểu tượng thao tác nhanh hiện khi rê chuột vào dòng bài: cắt đoạn / kẹp thư / ghim giây / gạch bỏ (vector thuần, không hộp nút)
                                Row {
                                    anchors.right: parent.right; anchors.rightMargin: 2
                                    anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 2
                                    spacing: 3
                                    visible: songRow.rowHot
                                    z: 2
                                    // cắt một đoạn của bài (chiếc kéo nét mực)
                                    Item {
                                        width: 18; height: 18
                                        Shape {
                                            anchors.centerIn: parent; width: 13; height: 13
                                            preferredRendererType: Shape.CurveRenderer
                                            ShapePath {
                                                strokeColor: actClipMa.containsMouse || songRow.trimmed ? win.ink : win.inkSoft
                                                strokeWidth: actClipMa.containsMouse ? 1.55 : 1.3; fillColor: "transparent"
                                                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                                // hai vòng tay kéo bên trái
                                                startX: 3.2; startY: 2.0
                                                PathArc { x: 3.2; y: 5.6; radiusX: 1.8; radiusY: 1.8 }
                                                PathArc { x: 3.2; y: 2.0; radiusX: 1.8; radiusY: 1.8 }
                                                PathMove { x: 3.2; y: 7.4 }
                                                PathArc { x: 3.2; y: 11.0; radiusX: 1.8; radiusY: 1.8 }
                                                PathArc { x: 3.2; y: 7.4; radiusX: 1.8; radiusY: 1.8 }
                                                // hai lưỡi kéo cắt chéo sang phải
                                                PathMove { x: 4.8; y: 4.5 }
                                                PathLine { x: 11.5; y: 9.8 }
                                                PathMove { x: 4.8; y: 8.5 }
                                                PathLine { x: 11.5; y: 3.2 }
                                            }
                                        }
                                        MouseArea {
                                            id: actClipMa
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onContainsMouseChanged: {
                                                if (containsMouse) { win.recHoverRow = index; win.recHoverAct = "clip"; }
                                                else if (win.recHoverRow === index && win.recHoverAct === "clip") { win.recHoverRow = -1; win.recHoverAct = ""; }
                                            }
                                            onClicked: clipSheet.openFor(index)
                                        }
                                    }
                                    // kẹp thư
                                    Item {
                                        width: 18; height: 18
                                        Shape {
                                            anchors.centerIn: parent; width: 10; height: 14
                                            preferredRendererType: Shape.CurveRenderer
                                            ShapePath {
                                                strokeColor: actLetterMa.containsMouse || model.letter !== "" ? win.ink : win.inkSoft
                                                strokeWidth: actLetterMa.containsMouse ? 1.65 : 1.35; fillColor: "transparent"
                                                capStyle: ShapePath.RoundCap
                                                startX: 6.5; startY: 10.5
                                                PathLine { x: 6.5; y: 3 }
                                                PathArc { x: 2.5; y: 3; radiusX: 2; radiusY: 2; direction: PathArc.Counterclockwise }
                                                PathLine { x: 2.5; y: 11.5 }
                                                PathArc { x: 8.5; y: 11.5; radiusX: 3; radiusY: 2.5; direction: PathArc.Counterclockwise }
                                                PathLine { x: 8.5; y: 2 }
                                            }
                                        }
                                        MouseArea {
                                            id: actLetterMa
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onContainsMouseChanged: {
                                                if (containsMouse) { win.recHoverRow = index; win.recHoverAct = "letter"; }
                                                else if (win.recHoverRow === index && win.recHoverAct === "letter") { win.recHoverRow = -1; win.recHoverAct = ""; }
                                            }
                                            onClicked: {
                                                win.recSel = index;
                                                letterIn.text = model.letter;
                                                win.recPanel = "letter";
                                                letterIn.forceActiveFocus();
                                            }
                                        }
                                    }
                                    // ghim một giây (tờ note gập góc)
                                    Item {
                                        width: 18; height: 18
                                        Shape {
                                            anchors.centerIn: parent; width: 13; height: 13
                                            preferredRendererType: Shape.CurveRenderer
                                            ShapePath {
                                                strokeColor: actPinMa.containsMouse || model.pinAt >= 0 ? "#8a4b08" : win.inkSoft
                                                strokeWidth: actPinMa.containsMouse ? 1.55 : 1.25
                                                fillColor: model.pinAt >= 0 || actPinMa.containsMouse ? Qt.rgba(0.95, 0.84, 0.36, 0.55) : "transparent"
                                                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                                startX: 1.5; startY: 1.5
                                                PathLine { x: 11.5; y: 1.5 }
                                                PathLine { x: 11.5; y: 8.2 }
                                                PathLine { x: 8.2; y: 11.5 }
                                                PathLine { x: 1.5; y: 11.5 }
                                                PathLine { x: 1.5; y: 1.5 }
                                                PathMove { x: 8.2; y: 11.5 }
                                                PathLine { x: 8.2; y: 8.2 }
                                                PathLine { x: 11.5; y: 8.2 }
                                            }
                                        }
                                        MouseArea {
                                            id: actPinMa
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onContainsMouseChanged: {
                                                if (containsMouse) { win.recHoverRow = index; win.recHoverAct = "pin"; }
                                                else if (win.recHoverRow === index && win.recHoverAct === "pin") { win.recHoverRow = -1; win.recHoverAct = ""; }
                                            }
                                            onClicked: {
                                                win.recSel = index;
                                                var st = model.clipStart || 0;
                                                var en = model.clipEnd > st ? model.clipEnd : model.dur;
                                                pinNote.at = model.pinAt >= 0 ? Math.max(st, Math.min(en, model.pinAt)) : Math.round(st + (en - st) * 0.3);
                                                pinIn.text = model.pinText;
                                                win.recPanel = "pin";
                                                pinIn.forceActiveFocus();
                                            }
                                        }
                                    }
                                    // gạch bỏ bài (đỏ hoa hồng dịu)
                                    Item {
                                        width: 16; height: 18
                                        Shape {
                                            anchors.centerIn: parent; width: 9; height: 9
                                            preferredRendererType: Shape.CurveRenderer
                                            ShapePath {
                                                strokeColor: actDelMa.containsMouse ? "#9f1239" : "#be3455"
                                                strokeWidth: actDelMa.containsMouse ? 1.75 : 1.45; fillColor: "transparent"
                                                capStyle: ShapePath.RoundCap
                                                startX: 1.5; startY: 1.5
                                                PathLine { x: 7.5; y: 7.5 }
                                                PathMove { x: 7.5; y: 1.5 }
                                                PathLine { x: 1.5; y: 7.5 }
                                            }
                                        }
                                        MouseArea {
                                            id: actDelMa
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onContainsMouseChanged: {
                                                if (containsMouse) { win.recHoverRow = index; win.recHoverAct = "del"; }
                                                else if (win.recHoverRow === index && win.recHoverAct === "del") { win.recHoverRow = -1; win.recHoverAct = ""; }
                                            }
                                            onClicked: win.removeSong(index)
                                        }
                                    }
                                }
                            }
                        }

                        // lời nhắc viết chì dịu ở dòng cuối mặt A: dạy người dùng bấm vào bài để kẹp thư / ghim giây (tự ẩn khi đã có thư/ghim, hiện lại tên thao tác khi rê chuột)
                        Text {
                            visible: recList.count > 0 && win.recInkIdx < 0 && win.recSent === "" && win.recPanel === ""
                                     && (win.recHoverAct !== "" || !win.recHasNotes)
                            x: win.colX(0); y: win.rowBase(10) - height + 1
                            width: win.colW
                            elide: Text.ElideRight
                            text: win.recHoverAct === "clip"
                                ? win.tr("cắt một đoạn của bài này", "trim a clip of this song")
                                : win.recHoverAct === "letter"
                                    ? win.tr("kẹp thư sau bài này", "tuck a letter after this song")
                                    : win.recHoverAct === "pin"
                                        ? win.tr("ghim lời nhắn vào một giây", "pin a note to a moment")
                                        : win.recHoverAct === "del"
                                            ? win.tr("gạch bài này khỏi băng", "cross this song out")
                                            : win.recHoverAct === "row"
                                                ? win.tr("bấm để cắt đoạn, kẹp thư, ghim giây hoặc gạch", "click to trim, tuck a letter, pin or remove")
                                                : win.tr("bấm vào tên bài để cắt đoạn, kẹp thư hoặc ghim giây", "click a song to trim, tuck a letter or pin a moment")
                            font.family: win.handFont; font.pixelSize: 11
                            color: win.recHoverAct === "del" ? "#be3455" : Qt.rgba(0.2, 0.15, 0.11, win.recHoverAct !== "" ? 0.78 : 0.52)
                        }

                        // dòng trống kế tiếp: viết thêm bài
                        Item {
                            readonly property var at: win.recNext
                            visible: recList.count < win.recMax && win.recInkIdx < 0 && win.recSent === ""
                            x: win.colX(at.side); y: win.rowBase(at.row) - height
                            width: win.colW; height: win.recPitch
                            Text {
                                id: addText
                                y: 3
                                text: recList.count === 0 ? win.tr("bấm vào đây để chọn bài đầu tiên", "click here to pick the first song")
                                                              : win.tr("thêm bài", "add a song")
                                font.family: win.handFont; font.pixelSize: 14
                                font.underline: addArea.containsMouse
                                color: addArea.containsMouse ? win.ink : Qt.rgba(0.17, 0.13, 0.1, 0.55)
                            }
                            MouseArea {
                                id: addArea
                                width: addText.implicitWidth + 12; height: parent.height + 6; y: -3
                                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: win.recPanel = "picker"
                            }
                        }
                    }
                }

                // ---- đóng hộp để gửi; chưa đủ thì ghi lý do ngay trên hộp ----
                // tách rạch ròi vùng bấm 'về kệ' (y=26), vùng 'gấp hộp lại' và dòng 'đổi người nhận' bên dưới
                readonly property bool sendHot: win.recBlock === "" && recCaseArea.containsMouse && !pickRecArea.containsMouse && !recBackArea.containsMouse
                MouseArea {
                    id: recCaseArea
                    x: 10; y: 92; width: 318; height: 248
                    enabled: win.mode === "record" && win.recSent === "" && win.recPanel === ""
                    hoverEnabled: true
                    cursorShape: win.recBlock === "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (win.recBlock === "") { win.recSent = "sending"; recSendT.restart(); }
                }
                Timer { id: recSendT; interval: win.lite ? 10 : 1700; onTriggered: win.recSent = "sent" }
                Column {
                    x: 34; y: 236
                    width: 266
                    spacing: 4
                    opacity: win.recSent === "" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 240 } }
                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: win.recBlock === ""
                            ? win.tr("gấp hộp lại, gửi cho " + win.recToText + (win.recTo.length > 1 ? " (" + win.recTo.length + " bạn)" : ""),
                                     "close the case to send to " + win.recToText + (win.recTo.length > 1 ? " (" + win.recTo.length + " friends)" : ""))
                            : win.recBlock
                        font.family: win.handFont; font.pixelSize: win.recBlock === "" ? 20 : 17
                        font.underline: recDesk.sendHot
                        color: win.recBlock === "" ? (recDesk.sendHot ? "#fff6e6" : Qt.rgba(0.95, 0.9, 0.82, 0.9))
                                                   : Qt.rgba(0.95, 0.9, 0.82, 0.62)
                    }
                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        visible: win.recBlock === ""
                        text: win.recTo.length > 1
                            ? win.tr("mỗi bạn có 7 ngày để mở, không mở thì băng quay về", "each friend has 7 days to open it, otherwise it comes back")
                            : win.tr("bạn ấy có 7 ngày để mở, không mở thì băng quay về", "they have 7 days to open it, otherwise it comes back")
                        font.family: win.handFont; font.pixelSize: 13
                        color: Qt.rgba(0.95, 0.9, 0.82, 0.56)
                    }
                    // dòng viết tay đổi/thêm người nhận nằm tách biệt bên dưới vùng gấp hộp
                    Item {
                        width: pickRecText.implicitWidth + 18; height: pickRecText.implicitHeight + 12
                        z: 2
                        Row {
                            y: 8
                            spacing: 6
                            Text {
                                id: pickRecText
                                text: win.recTo.length === 0
                                    ? win.tr("chọn người nhận", "pick who gets it")
                                    : win.recTo.length === 1
                                        ? win.tr("đổi hoặc thêm người nhận", "change or add friends")
                                        : win.tr("đổi người nhận (" + win.recTo.length + " bạn)", "edit recipients (" + win.recTo.length + " friends)")
                                font.family: win.handFont; font.pixelSize: 16
                                font.underline: pickRecArea.containsMouse || win.recTo.length === 0
                                color: win.recTo.length === 0
                                    ? (pickRecArea.containsMouse ? "#fecdd3" : "#fda4af")
                                    : (pickRecArea.containsMouse ? "#fff6e6" : win.accentColor)
                            }
                        }
                        MouseArea {
                            id: pickRecArea
                            anchors.fill: parent; anchors.margins: -4
                            enabled: win.mode === "record" && win.recSent === ""
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { win.recFriendQuery = ""; win.recPanel = win.recPanel === "friends" ? "" : "friends"; }
                        }
                    }
                }
                // về kệ: cuộn làm dở để nguyên trên bàn
                Text {
                    id: recBack
                    x: 34; y: 26
                    text: win.tr("về kệ, để dành làm tiếp", "back to the shelf, finish later")
                    visible: win.recSent === ""
                    font.family: win.handFont; font.pixelSize: 17
                    font.underline: recBackArea.containsMouse
                    color: recBackArea.containsMouse ? "#fff6e6" : Qt.rgba(0.95, 0.9, 0.82, 0.62)
                    MouseArea {
                        id: recBackArea
                        anchors.fill: parent; anchors.margins: -8
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: win.leaveRecord()
                    }
                }
                // gửi xong
                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    opacity: win.recSent === "" ? 0 : 1
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 500 } }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 720; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                        text: win.recSent === "sending" ? win.tr("đang gửi...", "sending...")
                                                        : win.tr("đã gửi cho " + win.recToText, "sent to " + win.recToText)
                        font.family: win.handFont; font.pixelSize: 34
                        color: "#fff6e6"
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: win.recSent === "sent"
                        text: win.recTo.length > 1
                            ? win.tr("nghe xong là các bạn ấy báo cho mình biết", "you will hear back once they finish it")
                            : win.tr("nghe xong là bạn ấy báo cho mình biết", "you will hear back once they finish it")
                        font.family: win.handFont; font.pixelSize: 19
                        color: Qt.rgba(0.95, 0.9, 0.82, 0.75)
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: win.recSent === "sent"
                        text: win.tr("về kệ", "back to the shelf")
                        font.family: win.handFont; font.pixelSize: 22
                        font.underline: sentBack.containsMouse
                        color: sentBack.containsMouse ? "#fff6e6" : Qt.rgba(0.95, 0.9, 0.82, 0.85)
                        MouseArea {
                            id: sentBack
                            anchors.fill: parent; anchors.margins: -8
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { recList.clear(); win.recRev++; win.recName = ""; win.leaveRecord(); }
                        }
                    }
                }

                // ---- bút bi: nằm yên bên phải bìa; viết thì cầm dựng xiên lên, ngòi bám đúng xương nét đang viết ----
                Item {
                    id: recPen
                    anchors.fill: parent
                    readonly property var p: recDesk.rr.pen
                    readonly property var h: recDesk.rr.penHold
                    readonly property point restTip: Qt.point(p.rest[0] - p.mid[0] + p.tip[0], p.rest[1] - p.mid[1] + p.tip[1])
                    readonly property var row: win.recInkIdx >= 0 ? (win.recSides.list[win.recInkIdx] || null) : null
                    readonly property bool writing: row !== null && win.recInk > 0 && win.recInk < 1
                    readonly property var tip: win.recTipAt(win.recT)
                    // trước khi viết: ngòi chờ ở đầu dòng; viết xong: dừng ở cuối nét
                    readonly property point tipAt: !row ? restTip
                        : win.cardPt(win.colX(row.side) + tip.x, win.rowBase(row.row) - win.recPitch + tip.y)
                    property real tx: tipAt.x
                    property real ty: tipAt.y
                    Behavior on tx { enabled: !recPen.writing; NumberAnimation { duration: win.lite ? 0 : 420; easing.type: Easing.InOutCubic } }
                    Behavior on ty { enabled: !recPen.writing; NumberAnimation { duration: win.lite ? 0 : 420; easing.type: Easing.InOutCubic } }
                    // cầm lên (0 nằm, 1 cầm); nhấc ngòi khỏi giấy giữa hai nét
                    property real held: row !== null ? 1 : 0
                    Behavior on held { NumberAnimation { duration: win.lite ? 0 : 300; easing.type: Easing.InOutCubic } }
                    property real hop: row !== null && !(writing && tip.down) ? 1 : 0
                    Behavior on hop { NumberAnimation { duration: win.lite ? 0 : 70 } }
                    opacity: 1 - 0.6 * recDesk.away
                    Image {
                        x: recPen.tx - recPen.p.tip[0]; y: recPen.ty - recPen.p.tip[1]
                        width: recPen.p.rect[2]; height: recPen.p.rect[3]
                        source: "render/rec_pen.png"; smooth: true; mipmap: true
                        opacity: 1 - recPen.held
                        visible: opacity > 0
                    }
                    // nhìn từ trên xuống: nhấc ngòi thì cả bút dời nhẹ về phía tay, bóng tách khỏi ngòi
                    Image {
                        x: recPen.tx - recPen.h.tip[0] + 3 * recPen.hop; y: recPen.ty - recPen.h.tip[1] + 2 * recPen.hop
                        width: recPen.h.rect[2]; height: recPen.h.rect[3]
                        source: "render/rec_pen_hold.png"; smooth: true; mipmap: true
                        opacity: recPen.held
                        visible: opacity > 0
                        transform: Rotation {
                            origin.x: recPen.h.tip[0]; origin.y: recPen.h.tip[1]
                            // cổ tay lắc nhẹ theo nét lên xuống
                            angle: recPen.writing ? (recPen.tip.y - win.recBase * 0.6) * 0.25 : 0
                            Behavior on angle { NumberAnimation { duration: win.lite ? 0 : 90 } }
                        }
                    }
                }

                // ================= các tờ phiếu nổi trên bàn =================
                // bấm ra ngoài phiếu thì đóng
                MouseArea {
                    anchors.fill: parent
                    enabled: win.recPanel !== ""
                    onClicked: { win.recPanel = ""; win.recSel = -1; }
                }

                // ---- chọn người nhận: tờ giấy kẻ ngang viết tay hỗ trợ rõ 2 chế độ (1 bạn / nhiều bạn) ----
                PaperSlip {
                    id: friendSlip
                    shown: win.recPanel === "friends"
                    x: 262; y: 254
                    width: 300
                    height: 136 + Math.max(1, win.recFilteredFriends.length) * 36 + (win.recMulti ? 28 : 0) + 46
                    rotation: -1.5

                    // Nuốt click bên trong tờ giấy để không đóng nhầm khi bấm vào nền trống
                    MouseArea { anchors.fill: parent }

                    // Tiêu đề + 2 lựa chọn viết tay (gạch chân bút bi / đánh dấu ấm, không khung nút cứng)
                    Text {
                        x: 18; y: 12
                        text: win.tr("tặng cho", "for")
                        font.family: win.handFont; font.pixelSize: 20; color: win.ink
                    }
                    Row {
                        id: modeToggle
                        x: 18; y: 48
                        spacing: 22
                        Repeater {
                            model: [
                                { multi: false, vi: "1 bạn", en: "1 friend" },
                                { multi: true,  vi: "nhiều bạn", en: "several friends" }
                            ]
                            Item {
                                readonly property bool active: win.recMulti === modelData.multi
                                width: modeTxt.implicitWidth + 8; height: 28
                                Rectangle {
                                    visible: parent.active
                                    anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                                    width: parent.width; height: 2
                                    color: win.ink
                                }
                                Rectangle {
                                    visible: parent.active
                                    anchors.fill: parent; anchors.topMargin: 2; anchors.bottomMargin: 2
                                    radius: 4
                                    color: Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.26)
                                }
                                Text {
                                    id: modeTxt
                                    anchors.centerIn: parent
                                    text: win.tr(modelData.vi, modelData.en)
                                    font.family: win.handFont; font.pixelSize: 16
                                    color: parent.active || modeMa.containsMouse ? win.ink : Qt.rgba(0.2, 0.15, 0.11, 0.56)
                                }
                                MouseArea {
                                    id: modeMa
                                    anchors.fill: parent; anchors.margins: -4
                                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.setRecMulti(modelData.multi)
                                }
                            }
                        }
                    }

                    // Ô lọc nhanh tên bạn trên dòng kẻ
                    Item {
                        x: 18; y: 84
                        width: friendSlip.width - 36; height: 28
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(0.22, 0.34, 0.56, friendSearch.activeFocus ? 0.65 : 0.28) }
                        TextInput {
                            id: friendSearch
                            anchors.left: parent.left; anchors.right: clearSearchBtn.left; anchors.verticalCenter: parent.verticalCenter
                            anchors.rightMargin: 6
                            text: win.recFriendQuery
                            onTextEdited: win.recFriendQuery = text
                            font.family: win.handFont; font.pixelSize: 16
                            color: win.ink; selectionColor: win.accentA(0.35)
                            clip: true
                        }
                        Text {
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                            visible: friendSearch.text === "" && friendSearch.displayText === "" && !friendSearch.inputMethodComposing
                            text: win.tr("tìm tên bạn...", "search friends...")
                            font.family: win.handFont; font.pixelSize: 15
                            color: Qt.rgba(0.2, 0.15, 0.11, 0.44)
                        }
                        Item {
                            id: clearSearchBtn
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            width: visible ? 18 : 0; height: 18
                            visible: win.recFriendQuery !== ""
                            Shape {
                                anchors.centerIn: parent; width: 10; height: 10
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeColor: "#be3455"; strokeWidth: 1.6; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                                    startX: 2; startY: 2
                                    PathLine { x: 8; y: 8 }
                                    PathMove { x: 8; y: 2 }
                                    PathLine { x: 2; y: 8 }
                                }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { win.recFriendQuery = ""; friendSearch.text = ""; } }
                        }
                    }

                    // Hàng thao tác nhanh khi ở chế độ nhiều bạn (viết tay cùng bộ font giấy nháp)
                    Item {
                        x: 18; y: 118
                        width: friendSlip.width - 36; height: win.recMulti ? 26 : 0
                        visible: win.recMulti
                        Row {
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                            spacing: 16
                            Text {
                                text: win.tr("chọn tất cả", "select all")
                                font.family: win.handFont; font.pixelSize: 14
                                font.underline: allMa.containsMouse
                                color: win.recTo.length === win.friends.length ? Qt.rgba(0.2, 0.15, 0.11, 0.38) : win.ink
                                MouseArea {
                                    id: allMa
                                    anchors.fill: parent; anchors.margins: -4
                                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.recTo = win.friends.slice()
                                }
                            }
                            Text {
                                visible: win.recTo.length > 0
                                text: win.tr("bỏ chọn", "clear")
                                font.family: win.handFont; font.pixelSize: 14
                                font.underline: clrMa.containsMouse
                                color: clrMa.containsMouse ? "#9f1239" : "#be3455"
                                MouseArea {
                                    id: clrMa
                                    anchors.fill: parent; anchors.margins: -4
                                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.recTo = []
                                }
                            }
                        }
                    }

                    // Danh sách bạn bè
                    Column {
                        x: 0; y: win.recMulti ? 148 : 122
                        width: friendSlip.width
                        Repeater {
                            model: win.recFilteredFriends
                            Item {
                                readonly property bool on: win.recTo.indexOf(modelData) >= 0
                                width: friendSlip.width; height: 36
                                Rectangle {
                                    anchors.fill: parent
                                    color: parent.on
                                        ? Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.18)
                                        : (fArea.containsMouse ? Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.09) : "transparent")
                                }
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(0.35, 0.5, 0.7, 0.24) }
                                Rectangle {
                                    x: 18; width: 16; height: 16
                                    radius: win.recMulti ? 3 : 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: parent.on && win.recMulti ? win.ink : "transparent"
                                    border.width: 1.5
                                    border.color: parent.on ? win.ink : Qt.rgba(0.2, 0.15, 0.11, 0.42)
                                    Rectangle {
                                        anchors.centerIn: parent; width: 7; height: 7; radius: 3.5
                                        color: win.ink
                                        visible: parent.parent.on && !win.recMulti
                                    }
                                    Shape {
                                        anchors.centerIn: parent; width: 10; height: 8
                                        visible: parent.parent.on && win.recMulti
                                        preferredRendererType: Shape.CurveRenderer
                                        ShapePath {
                                            strokeColor: "#fff8ec"; strokeWidth: 1.7; fillColor: "transparent"
                                            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                            startX: 1.5; startY: 4.4
                                            PathLine { x: 4.0; y: 6.9 }
                                            PathLine { x: 9.0; y: 1.4 }
                                        }
                                    }
                                }
                                Text {
                                    x: 44; anchors.verticalCenter: parent.verticalCenter
                                    text: modelData
                                    font.family: win.handFont; font.pixelSize: 18
                                    color: parent.on || fArea.containsMouse ? win.ink : win.inkSoft
                                }
                                MouseArea {
                                    id: fArea
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.pickFriend(modelData)
                                }
                            }
                        }
                        Item {
                            visible: win.recFilteredFriends.length === 0
                            width: friendSlip.width; height: 36
                            Text {
                                anchors.centerIn: parent
                                text: win.tr("không tìm thấy bạn nào", "no matching friends")
                                font.family: win.handFont; font.pixelSize: 15
                                color: Qt.rgba(0.2, 0.15, 0.11, 0.52)
                            }
                        }
                    }

                    // Chân phiếu: đếm người nhận + chữ 'xong' viết tay gạch chân
                    Item {
                        x: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 10
                        width: friendSlip.width - 36; height: 28
                        Text {
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                            text: win.recTo.length === 0
                                ? win.tr("chọn ít nhất 1 bạn", "pick at least 1 friend")
                                : win.tr("đã chọn " + win.recTo.length + " bạn", win.recTo.length + (win.recTo.length === 1 ? " friend selected" : " friends selected"))
                            font.family: win.handFont; font.pixelSize: 14
                            color: win.recTo.length === 0 ? "#be3455" : Qt.rgba(0.2, 0.15, 0.11, 0.68)
                        }
                        Text {
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            text: win.tr("xong", "done")
                            font.family: win.handFont; font.pixelSize: 18
                            font.underline: true
                            color: doneRecMa.containsMouse ? "#0f1c4d" : win.ink
                            MouseArea {
                                id: doneRecMa
                                anchors.fill: parent; anchors.margins: -6
                                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: win.recPanel = ""
                            }
                        }
                    }
                }

                // ---- chọn bài: tờ danh sách trượt vào từ mép phải ----
                Item {
                    id: picker
                    readonly property bool shown: win.recPanel === "picker"
                    width: 360; height: 700
                    y: 40
                    x: shown ? 1000 - width - 24 : 1040
                    rotation: shown ? 1 : 4
                    Behavior on x { NumberAnimation { duration: win.lite ? 0 : 480; easing.type: Easing.OutCubic } }
                    Behavior on rotation { NumberAnimation { duration: win.lite ? 0 : 480; easing.type: Easing.OutCubic } }
                    visible: x < 1000
                    readonly property var rows: {
                        var q = win.recQuery.trim().toLowerCase(), out = [];
                        for (var i = 0; i < win.sampleLib.length; i++) {
                            var s = win.sampleLib[i];
                            if (q === "" || (s.title + " " + s.artist).toLowerCase().indexOf(q) >= 0) out.push(i);
                        }
                        return out;
                    }
                    Rectangle {
                        x: 8; y: 14; width: parent.width; height: parent.height
                        color: "#000000"; opacity: 0.45
                        layer.enabled: !win.lite
                        layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 32 }
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: win.paper; radius: 2
                        MouseArea { anchors.fill: parent }
                        Rectangle { x: 0; y: 104; width: parent.width; height: 1; color: Qt.rgba(0.75, 0.3, 0.25, 0.55) }
                        Text {
                            x: 20; y: 12
                            text: win.tr("chọn bài cho cuộn băng", "pick songs for the tape")
                            font.family: win.handFont; font.pixelSize: 21; color: win.ink
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 18; y: 18
                            text: win.tr("xong", "done")
                            font.family: win.handFont; font.pixelSize: 18
                            font.underline: doneArea.containsMouse
                            color: win.ink
                            MouseArea { id: doneArea; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.recPanel = "" }
                        }
                        Text {
                            x: 20; y: 46
                            text: win.tr(recList.count + "/" + win.recMax + " bài · mặt A còn " + win.fmt(win.sideSec - win.recSides.a) + " · mặt B còn " + win.fmt(win.sideSec - win.recSides.b),
                                         recList.count + "/" + win.recMax + " songs · side A " + win.fmt(win.sideSec - win.recSides.a) + " left · side B " + win.fmt(win.sideSec - win.recSides.b) + " left")
                            font.family: win.handFont; font.pixelSize: 12
                            color: Qt.rgba(0.2, 0.15, 0.11, 0.65)
                        }
                        // ô tìm: một dòng kẻ bút chì
                        TextInput {
                            id: qIn
                            x: 20; y: 72; width: parent.width - 40; height: 26
                            text: win.recQuery
                            onTextEdited: win.recQuery = text
                            font.family: win.handFont; font.pixelSize: 17
                            color: win.ink
                            clip: true
                            Text {
                                visible: qIn.text === "" && qIn.displayText === "" && !qIn.inputMethodComposing
                                text: win.tr("tìm theo tên bài, ca sĩ", "search by song or artist")
                                font: qIn.font
                                color: Qt.rgba(0.2, 0.15, 0.11, 0.4)
                            }
                            Rectangle { y: parent.height - 2; width: parent.width; height: 1; color: Qt.rgba(0.2, 0.15, 0.11, 0.3) }
                        }
                        Flickable {
                            id: pickList
                            x: 0; y: 106
                            width: parent.width; height: parent.height - 112
                            contentHeight: picker.rows.length * 44
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            Column {
                                Repeater {
                                    model: picker.rows
                                    Item {
                                        readonly property var s: win.sampleLib[modelData]
                                        readonly property bool has: win.recHas(modelData)
                                        readonly property bool fits: has || win.recFits(s.dur)
                                        width: picker.width; height: 44
                                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(0.35, 0.5, 0.7, 0.28) }
                                        Rectangle { anchors.fill: parent; color: win.accentA(0.14); visible: pArea.containsMouse && parent.fits && !parent.has }
                                        // đã có trên băng: dấu tích bút bi
                                        Shape {
                                            visible: parent.has
                                            x: 16; y: 15; width: 14; height: 12
                                            ShapePath {
                                                strokeColor: win.ink; strokeWidth: 1.8; fillColor: "transparent"
                                                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                                startX: 1; startY: 6
                                                PathLine { x: 5; y: 11 }
                                                PathLine { x: 14; y: 0 }
                                            }
                                        }
                                        Text {
                                            x: 38; y: 4; width: parent.width - 100
                                            elide: Text.ElideRight
                                            text: s.title
                                            font.family: win.handFont; font.pixelSize: 17
                                            color: parent.fits ? win.ink : Qt.rgba(0.2, 0.15, 0.11, 0.35)
                                        }
                                        Text {
                                            x: 38; y: 25; width: parent.width - 100
                                            elide: Text.ElideRight
                                            text: !s.yt ? s.artist + win.tr(" · chưa có bản online", " · no online version")
                                                 : parent.has ? s.artist + win.tr(" · đã có trên băng", " · on the tape")
                                                 : !parent.fits ? s.artist + (recList.count >= win.recMax ? win.tr(" · băng đủ 10 bài", " · tape has 10 songs") : win.tr(" · không đủ chỗ trên băng", " · not enough tape left"))
                                                 : s.artist
                                            font.family: win.handFont; font.pixelSize: 12
                                            color: !s.yt ? win.rust : Qt.rgba(0.2, 0.15, 0.11, 0.6)
                                        }
                                        Text {
                                            anchors.right: parent.right; anchors.rightMargin: 20; y: 12
                                            text: win.fmt(s.dur)
                                            font.family: win.handFont; font.pixelSize: 13
                                            color: Qt.rgba(0.2, 0.15, 0.11, 0.6)
                                        }
                                        MouseArea {
                                            id: pArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: parent.fits && !parent.has ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: if (!parent.has) win.addSong(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- phiếu một bài: cắt đoạn, kẹp thư, ghim giây, gạch bỏ ----
                PaperSlip {
                    id: songSlip
                    readonly property var at: win.recSel >= 0 ? (win.recSides.list[win.recSel] || null) : null
                    readonly property var s: win.recSel >= 0 && win.recSel < recList.count ? recList.get(win.recSel) : null
                    readonly property point anchorPt: at ? win.cardPt(win.colX(at.side) + 40, win.rowBase(at.row) + 8) : Qt.point(500, 400)
                    shown: win.recPanel === "song" && s !== null
                    x: Math.max(16, Math.min(1000 - width - 16, anchorPt.x - 30)); y: Math.min(780 - height - 16, anchorPt.y)
                    width: 288; height: 218
                    rotation: 1.5
                    Text {
                        x: 18; y: 10; width: parent.width - 36
                        elide: Text.ElideRight
                        text: songSlip.s ? (win.recSel + 1) + ". " + songSlip.s.title : ""
                        font.family: win.handFont; font.pixelSize: 19; color: win.ink
                    }
                    Rectangle { x: 0; y: 44; width: parent.width; height: 1; color: Qt.rgba(0.75, 0.3, 0.25, 0.55) }
                    Column {
                        x: 18; y: 54
                        spacing: 6
                        SlipAction {
                            label: songSlip.s && win.isTrimmed(songSlip.s)
                                ? win.tr("sửa đoạn cắt (" + win.fmt(songSlip.s.clipStart) + "–" + win.fmt(songSlip.s.clipEnd) + ")",
                                         "edit clip (" + win.fmt(songSlip.s.clipStart) + "–" + win.fmt(songSlip.s.clipEnd) + ")")
                                : win.tr("cắt một đoạn của bài này", "trim a clip of this song")
                            onClicked: clipSheet.openFor(win.recSel)
                        }
                        SlipAction {
                            label: songSlip.s && songSlip.s.letter !== "" ? win.tr("sửa thư kẹp sau bài này", "edit the letter after this song")
                                                                          : win.tr("kẹp thư sau bài này", "tuck a letter after this song")
                            onClicked: { letterIn.text = songSlip.s.letter; win.recPanel = "letter"; letterIn.forceActiveFocus(); }
                        }
                        SlipAction {
                            label: songSlip.s && songSlip.s.pinAt >= 0 ? win.tr("sửa ghim ở " + win.fmt(songSlip.s.pinAt), "edit the note at " + win.fmt(songSlip.s.pinAt))
                                                                       : win.tr("ghim lời nhắn vào một giây", "pin a note to a moment")
                            onClicked: {
                                var st = songSlip.s.clipStart || 0;
                                var en = songSlip.s.clipEnd > st ? songSlip.s.clipEnd : songSlip.s.dur;
                                pinNote.at = songSlip.s.pinAt >= 0 ? Math.max(st, Math.min(en, songSlip.s.pinAt)) : Math.round(st + (en - st) * 0.3);
                                pinIn.text = songSlip.s.pinText;
                                win.recPanel = "pin"; pinIn.forceActiveFocus();
                            }
                        }
                        SlipAction {
                            label: win.tr("gạch bài này", "cross this song out")
                            danger: true
                            onClicked: win.removeSong(win.recSel)
                        }
                    }
                }

                // ---- viết thư / ghim giây / cắt đoạn: nền tối dịu ----
                Rectangle {
                    anchors.fill: parent
                    color: "#000000"
                    opacity: win.recPanel === "letter" || win.recPanel === "pin" || win.recPanel === "clip" ? 0.5 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 300 } }
                    MouseArea { anchors.fill: parent; onClicked: { win.recPanel = ""; win.recSel = -1; } }
                }
                PaperSlip {
                    id: letterSheet
                    shown: win.recPanel === "letter"
                    width: 420; height: 560
                    x: (1000 - width) / 2; y: (780 - height) / 2 + (shown ? 0 : 60)
                    Behavior on y { NumberAnimation { duration: win.lite ? 0 : 420; easing.type: Easing.OutCubic } }
                    rotation: -1
                    readonly property int n: win.words(letterIn.text)
                    Text {
                        x: 24; y: 16; width: parent.width - 48
                        elide: Text.ElideRight
                        text: songSlip.s ? win.tr("kẹp sau bài " + (win.recSel + 1) + ", " + songSlip.s.title, "after song " + (win.recSel + 1) + ", " + songSlip.s.title) : ""
                        font.family: win.handFont; font.pixelSize: 15
                        color: Qt.rgba(0.2, 0.15, 0.11, 0.6)
                    }
                    // giấy kẻ dòng mờ như tờ thư bên người nhận
                    Repeater {
                        model: 15
                        Rectangle { x: 24; y: 76 + index * 28; width: letterSheet.width - 48; height: 1; color: Qt.rgba(0.35, 0.5, 0.7, 0.2) }
                    }
                    TextEdit {
                        id: letterIn
                        x: 24; y: 56; width: parent.width - 48; height: 15 * 28
                        wrapMode: TextEdit.Wrap
                        font.family: win.handFont; font.pixelSize: 19
                        color: win.ink
                        selectByMouse: true
                        property string ok: ""
                        // quá 200 chữ thì không nhận thêm chữ mới
                        onTextChanged: {
                            if (win.words(text) > 200) { var c = cursorPosition; text = win.wordCap(text, 200); cursorPosition = Math.min(c, text.length); }
                        }
                        Text {
                            visible: letterIn.text === "" && !letterIn.inputMethodComposing && letterIn.preeditText === ""
                            width: parent.width; wrapMode: Text.WordWrap
                            text: win.tr("viết gì đó cho bạn ấy đọc lúc nghe tới đây...", "write something they will read when the tape gets here...")
                            font: letterIn.font
                            color: Qt.rgba(0.2, 0.15, 0.11, 0.35)
                        }
                    }
                    Text {
                        x: 24; anchors.bottom: parent.bottom; anchors.bottomMargin: 18
                        text: win.tr(letterSheet.n + " / 200 chữ", letterSheet.n + " / 200 words")
                        font.family: win.handFont; font.pixelSize: 14
                        color: letterSheet.n >= 200 ? win.rust : Qt.rgba(0.2, 0.15, 0.11, 0.6)
                    }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 24
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 14
                        spacing: 22
                        SlipAction {
                            visible: songSlip.s !== null && songSlip.s.letter !== ""
                            label: win.tr("bỏ thư", "drop it"); danger: true
                            onClicked: { recList.setProperty(win.recSel, "letter", ""); win.recRev++; win.recPanel = ""; }
                        }
                        SlipAction {
                            label: win.tr("gấp lại, kẹp vào", "fold it in")
                            big: true
                            onClicked: { recList.setProperty(win.recSel, "letter", letterIn.text.trim()); win.recRev++; win.recPanel = ""; win.recSel = -1; }
                        }
                    }
                }

                // ---- ghim một giây: tờ giấy note bóc từ tập, nghe thử và chọn giây trên dòng kẻ ----
                Item {
                    id: pinNote
                    property int at: 0
                    property real previewPos: 0
                    property bool previewing: false
                    readonly property bool shown: win.recPanel === "pin"
                    readonly property var s: songSlip.s
                    readonly property int lo: s ? (s.clipStart || 0) : 0
                    readonly property int hi: s ? ((s.clipEnd > lo) ? s.clipEnd : s.dur) : 1
                    readonly property int span: Math.max(1, hi - lo)
                    readonly property int n: win.words(pinIn.text)
                    readonly property real dispPos: previewing ? previewPos : at
                    onShownChanged: {
                        if (!shown) previewing = false;
                        else previewPos = Math.max(lo, Math.min(hi, at));
                    }
                    onAtChanged: if (!previewing) previewPos = at
                    Timer {
                        interval: 50; repeat: true
                        running: pinNote.shown && pinNote.previewing && pinNote.s !== null
                        onTriggered: {
                            var nxt = pinNote.previewPos + 0.05;
                            if (nxt >= pinNote.hi) {
                                pinNote.previewPos = pinNote.hi;
                                pinNote.at = pinNote.hi;
                                pinNote.previewing = false;
                            } else {
                                pinNote.previewPos = nxt;
                                pinNote.at = Math.floor(nxt);
                            }
                        }
                    }
                    width: 360; height: 300
                    // bay lên từ tập giấy note góc dưới phải
                    x: shown ? (1000 - width) / 2 : recDesk.rr.pad.rest[0] - width / 2
                    y: shown ? (780 - height) / 2 : recDesk.rr.pad.rest[1] - 40
                    scale: shown ? 1 : 0.4
                    rotation: shown ? -2 : -6
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    Behavior on x { NumberAnimation { duration: win.lite ? 0 : 520; easing.type: Easing.OutCubic } }
                    Behavior on y { NumberAnimation { duration: win.lite ? 0 : 520; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: win.lite ? 0 : 520; easing.type: Easing.OutCubic } }
                    Behavior on rotation { NumberAnimation { duration: win.lite ? 0 : 520; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 200 } }
                    Item {
                        anchors.fill: parent
                        layer.enabled: !win.lite
                        layer.effect: MultiEffect { shadowEnabled: true; shadowOpacity: 0.45; shadowBlur: 0.35; shadowHorizontalOffset: 3; shadowVerticalOffset: 6 }
                        Image { anchors.fill: parent; source: "tex/sticky_y.png"; fillMode: Image.Stretch }
                    }
                    MouseArea { anchors.fill: parent }
                    Text {
                        x: 22; y: 14; width: parent.width - 44
                        elide: Text.ElideRight
                        text: pinNote.s ? win.tr("ghim ở " + win.fmt(pinNote.at) + " của " + pinNote.s.title, "pinned at " + win.fmt(pinNote.at) + " in " + pinNote.s.title) : ""
                        font.family: win.handFont; font.pixelSize: 18; color: win.ink
                    }
                    // nút nghe thử mực xanh + thước thời gian bút chì để nghe đúng đoạn rồi ghim
                    Item {
                        id: pinPlayBtn
                        x: 20; y: 55; width: 28; height: 28
                        Rectangle {
                            anchors.fill: parent; radius: 14
                            color: pinNote.previewing
                                ? win.accentA(0.28)
                                : (pinPlayMa.containsMouse ? win.accentA(0.18) : "transparent")
                            border.width: 1.4
                            border.color: pinNote.previewing || pinPlayMa.containsMouse ? win.ink : Qt.rgba(0.17, 0.13, 0.1, 0.45)
                            Behavior on color { enabled: !win.lite; ColorAnimation { duration: 150 } }
                        }
                        // biểu tượng phát / tạm dừng nét mực vector (không emoji)
                        Shape {
                            visible: !pinNote.previewing
                            anchors.centerIn: parent
                            width: 12; height: 12
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: win.ink; strokeWidth: 1.4; fillColor: win.ink
                                joinStyle: ShapePath.RoundJoin
                                startX: 3.4; startY: 1.6
                                PathLine { x: 10.6; y: 6.0 }
                                PathLine { x: 3.4; y: 10.4 }
                                PathLine { x: 3.4; y: 1.6 }
                            }
                        }
                        Shape {
                            visible: pinNote.previewing
                            anchors.centerIn: parent
                            width: 12; height: 12
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: win.ink; strokeWidth: 2.2; fillColor: "transparent"
                                capStyle: ShapePath.RoundCap
                                startX: 3.8; startY: 2.2
                                PathLine { x: 3.8; y: 9.8 }
                                PathMove { x: 8.2; y: 2.2 }
                                PathLine { x: 8.2; y: 9.8 }
                            }
                        }
                        MouseArea {
                            id: pinPlayMa
                            anchors.fill: parent; anchors.margins: -4
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!pinNote.s) return;
                                if (pinNote.previewing) {
                                    pinNote.previewing = false;
                                } else {
                                    if (pinNote.at >= pinNote.hi) pinNote.at = pinNote.lo;
                                    pinNote.previewPos = Math.max(pinNote.lo, pinNote.at);
                                    pinNote.previewing = true;
                                }
                            }
                        }
                    }
                    Item {
                        id: scrub
                        x: 56; y: 54; width: parent.width - 78; height: 38
                        readonly property real frac: Math.max(0, Math.min(1, (pinNote.dispPos - pinNote.lo) / pinNote.span))
                        Rectangle { y: 14; width: parent.width; height: 1.6; radius: 1; color: Qt.rgba(0.17, 0.13, 0.1, 0.36) }
                        Rectangle { y: 14; width: parent.width * scrub.frac; height: 2.0; radius: 1; color: Qt.rgba(0.13, 0.2, 0.44, 0.72) }
                        Rectangle {
                            x: parent.width * scrub.frac - 1.3
                            y: 4; width: 2.6; height: 21; radius: 1.2
                            color: win.ink
                        }
                        Text { y: 21; text: win.fmt(pinNote.lo); font.family: win.handFont; font.pixelSize: 11; color: Qt.rgba(0.17, 0.13, 0.1, 0.6) }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 21
                            text: pinNote.previewing
                                ? win.tr("đang nghe · bấm dừng để chốt", "playing · pause to lock")
                                : win.tr("bấm phát để nghe thử đoạn này", "press play to preview")
                            font.family: win.handFont; font.pixelSize: 11
                            color: pinNote.previewing ? win.ink : Qt.rgba(0.17, 0.13, 0.1, 0.52)
                        }
                        Text { anchors.right: parent.right; y: 21; text: pinNote.s ? win.fmt(pinNote.hi) : ""; font.family: win.handFont; font.pixelSize: 11; color: Qt.rgba(0.17, 0.13, 0.1, 0.6) }
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -6
                            cursorShape: Qt.SizeHorCursor
                            function setAt(mx) {
                                if (!pinNote.s) return;
                                var sec = pinNote.lo + Math.max(0, Math.min(1, mx / scrub.width)) * pinNote.span;
                                pinNote.previewPos = sec;
                                pinNote.at = Math.round(sec);
                            }
                            onPressed: (m) => setAt(m.x - 6)
                            onPositionChanged: (m) => { if (pressed) setAt(m.x - 6); }
                        }
                    }
                    TextEdit {
                        id: pinIn
                        x: 22; y: 104; width: parent.width - 44; height: 130
                        wrapMode: TextEdit.Wrap
                        font.family: win.handFont; font.pixelSize: 20
                        color: win.ink
                        selectByMouse: true
                        onTextChanged: {
                            if (win.words(text) > 30) { var c = cursorPosition; text = win.wordCap(text, 30); cursorPosition = Math.min(c, text.length); }
                        }
                        Text {
                            visible: pinIn.text === "" && !pinIn.inputMethodComposing && pinIn.preeditText === ""
                            width: parent.width; wrapMode: Text.WordWrap
                            text: win.tr("một câu ngắn, hiện lên đúng giây này lúc bạn ấy nghe", "a short line that pops up right at this second")
                            font: pinIn.font
                            color: Qt.rgba(0.2, 0.15, 0.11, 0.4)
                        }
                    }
                    Text {
                        x: 22; anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                        text: win.tr(pinNote.n + " / 30 chữ", pinNote.n + " / 30 words")
                        font.family: win.handFont; font.pixelSize: 13
                        color: pinNote.n >= 30 ? win.rust : Qt.rgba(0.2, 0.15, 0.11, 0.6)
                    }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 22
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                        spacing: 20
                        SlipAction {
                            visible: pinNote.s !== null && pinNote.s.pinAt >= 0
                            label: win.tr("bóc ra", "peel it off"); danger: true
                            onClicked: { recList.setProperty(win.recSel, "pinAt", -1); recList.setProperty(win.recSel, "pinText", ""); win.recRev++; win.recPanel = ""; }
                        }
                        SlipAction {
                            label: win.tr("dán lên", "stick it on")
                            big: true
                            enabled: pinIn.text.trim() !== ""
                            onClicked: { recList.setProperty(win.recSel, "pinAt", pinNote.at); recList.setProperty(win.recSel, "pinText", pinIn.text.trim()); win.recRev++; win.recPanel = ""; win.recSel = -1; }
                        }
                    }
                }

                // ---- cắt một đoạn của bài: tờ giấy nháp chọn [từ – đến], nghe thử, tự mờ nhẹ 1.5s hai đầu ----
                PaperSlip {
                    id: clipSheet
                    shown: win.recPanel === "clip" && songSlip.s !== null
                    readonly property var s: songSlip.s
                    readonly property int total: s ? Math.max(15, s.dur) : 180
                    readonly property int minLen: 15
                    property int cStart: 0
                    property int cEnd: 180
                    property real previewPos: 0
                    property bool previewing: false
                    property string dragEnd: ""           // "" | "start" | "end"
                    readonly property bool dirty: s !== null && (cStart > 0 || cEnd < s.dur)
                    width: 416; height: 274
                    x: (1000 - width) / 2; y: (780 - height) / 2 + (shown ? 0 : 40)
                    Behavior on y { NumberAnimation { duration: win.lite ? 0 : 380; easing.type: Easing.OutCubic } }
                    rotation: -1.1
                    function openFor(idx) {
                        if (idx < 0 || idx >= recList.count) return;
                        var t = recList.get(idx);
                        win.recSel = idx;
                        cStart = t.clipStart || 0;
                        cEnd = (t.clipEnd && t.clipEnd > cStart) ? t.clipEnd : t.dur;
                        previewPos = cStart;
                        previewing = false;
                        win.recPanel = "clip";
                    }
                    onShownChanged: if (!shown) previewing = false
                    Timer {
                        interval: 50; repeat: true
                        running: clipSheet.shown && clipSheet.previewing && clipSheet.s !== null
                        onTriggered: {
                            var nxt = clipSheet.previewPos + 0.05;
                            if (nxt >= clipSheet.cEnd) {
                                clipSheet.previewPos = clipSheet.cStart;
                                clipSheet.previewing = false;
                            } else {
                                clipSheet.previewPos = nxt;
                            }
                        }
                    }
                    // dòng kẻ mờ giấy nháp
                    Repeater {
                        model: 6
                        Rectangle { x: 22; y: 66 + index * 34; width: clipSheet.width - 44; height: 1; color: Qt.rgba(0.35, 0.5, 0.7, 0.16) }
                    }
                    Text {
                        x: 24; y: 14; width: parent.width - 48
                        elide: Text.ElideRight
                        text: clipSheet.s ? win.tr("cắt một đoạn của " + clipSheet.s.title, "trim a clip from " + clipSheet.s.title) : ""
                        font.family: win.handFont; font.pixelSize: 20; color: win.ink
                    }
                    Text {
                        x: 24; y: 44; width: parent.width - 48
                        elide: Text.ElideRight
                        text: win.tr("đoạn " + win.fmt(clipSheet.cEnd - clipSheet.cStart) + "  (" + win.fmt(clipSheet.cStart) + " – " + win.fmt(clipSheet.cEnd) + ")",
                                     win.fmt(clipSheet.cEnd - clipSheet.cStart) + " clip  (" + win.fmt(clipSheet.cStart) + " – " + win.fmt(clipSheet.cEnd) + ")")
                        font.family: win.handFont; font.pixelSize: 15
                        color: clipSheet.dirty ? win.ink : Qt.rgba(0.2, 0.15, 0.11, 0.62)
                    }
                    // nút phát thử đoạn đã cắt
                    Item {
                        id: clipPlayBtn
                        x: 22; y: 100; width: 32; height: 32
                        Rectangle {
                            anchors.fill: parent; radius: 16
                            color: clipSheet.previewing
                                ? win.accentA(0.28)
                                : (clipPlayMa.containsMouse ? win.accentA(0.18) : "transparent")
                            border.width: 1.5
                            border.color: clipSheet.previewing || clipPlayMa.containsMouse ? win.ink : Qt.rgba(0.17, 0.13, 0.1, 0.45)
                            Behavior on color { enabled: !win.lite; ColorAnimation { duration: 150 } }
                        }
                        Shape {
                            visible: !clipSheet.previewing
                            anchors.centerIn: parent; width: 12; height: 12
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: win.ink; strokeWidth: 1.4; fillColor: win.ink
                                joinStyle: ShapePath.RoundJoin
                                startX: 3.4; startY: 1.6
                                PathLine { x: 10.6; y: 6.0 }
                                PathLine { x: 3.4; y: 10.4 }
                                PathLine { x: 3.4; y: 1.6 }
                            }
                        }
                        Shape {
                            visible: clipSheet.previewing
                            anchors.centerIn: parent; width: 12; height: 12
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: win.ink; strokeWidth: 2.2; fillColor: "transparent"
                                capStyle: ShapePath.RoundCap
                                startX: 3.8; startY: 2.2
                                PathLine { x: 3.8; y: 9.8 }
                                PathMove { x: 8.2; y: 2.2 }
                                PathLine { x: 8.2; y: 9.8 }
                            }
                        }
                        MouseArea {
                            id: clipPlayMa
                            anchors.fill: parent; anchors.margins: -4
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!clipSheet.s) return;
                                if (clipSheet.previewing) {
                                    clipSheet.previewing = false;
                                } else {
                                    if (clipSheet.previewPos < clipSheet.cStart || clipSheet.previewPos >= clipSheet.cEnd)
                                        clipSheet.previewPos = clipSheet.cStart;
                                    clipSheet.previewing = true;
                                }
                            }
                        }
                    }
                    // thanh kéo 2 đầu mút [bắt đầu – kết thúc]
                    Item {
                        id: clipScrub
                        x: 66; y: 90; width: parent.width - 90; height: 64
                        readonly property real f0: Math.max(0, Math.min(1, clipSheet.cStart / clipSheet.total))
                        readonly property real f1: Math.max(f0, Math.min(1, clipSheet.cEnd / clipSheet.total))
                        readonly property real fp: Math.max(f0, Math.min(f1, clipSheet.previewPos / clipSheet.total))
                        // đường nền mờ toàn bộ bài
                        Rectangle { y: 25; width: parent.width; height: 2; radius: 1; color: Qt.rgba(0.17, 0.13, 0.1, 0.28) }
                        // vùng đoạn được chọn nổi bằng sắc màu accent + đường mực xanh
                        Rectangle {
                            x: parent.width * clipScrub.f0
                            y: 12; width: Math.max(4, parent.width * (clipScrub.f1 - clipScrub.f0)); height: 28; radius: 3
                            color: win.accentA(0.28)
                            border.width: 1; border.color: Qt.rgba(0.13, 0.2, 0.44, 0.35)
                        }
                        Rectangle {
                            x: parent.width * clipScrub.f0
                            y: 25; width: Math.max(4, parent.width * (clipScrub.f1 - clipScrub.f0)); height: 2.2; radius: 1
                            color: win.ink
                        }
                        // kim đang phát thử
                        Rectangle {
                            visible: clipSheet.previewing
                            x: parent.width * clipScrub.fp - 1
                            y: 10; width: 2; height: 32; radius: 1
                            color: "#be3455"
                        }
                        // tay kéo đầu trái (bắt đầu)
                        Item {
                            x: parent.width * clipScrub.f0 - 6; y: 6; width: 12; height: 40
                            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 4; width: 3; height: 32; radius: 1.5; color: win.ink }
                            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 0; width: 9; height: 9; radius: 4.5; color: win.ink }
                        }
                        // tay kéo đầu phải (kết thúc)
                        Item {
                            x: parent.width * clipScrub.f1 - 6; y: 6; width: 12; height: 40
                            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 4; width: 3; height: 32; radius: 1.5; color: win.ink }
                            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 0; width: 9; height: 9; radius: 4.5; color: win.ink }
                        }
                        Text { y: 44; text: "0:00"; font.family: win.handFont; font.pixelSize: 11; color: Qt.rgba(0.17, 0.13, 0.1, 0.55) }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 44
                            text: clipSheet.previewing
                                ? win.tr("đang nghe " + win.fmt(clipSheet.previewPos), "playing " + win.fmt(clipSheet.previewPos))
                                : win.tr("kéo 2 đầu mực để chọn đoạn", "drag both ink handles to trim")
                            font.family: win.handFont; font.pixelSize: 11
                            color: clipSheet.previewing ? win.ink : Qt.rgba(0.17, 0.13, 0.1, 0.56)
                        }
                        Text { anchors.right: parent.right; y: 44; text: win.fmt(clipSheet.total); font.family: win.handFont; font.pixelSize: 11; color: Qt.rgba(0.17, 0.13, 0.1, 0.55) }
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -6
                            cursorShape: Qt.SizeHorCursor
                            function secAt(mx) {
                                return Math.round(Math.max(0, Math.min(1, mx / clipScrub.width)) * clipSheet.total);
                            }
                            onPressed: (m) => {
                                var mx = m.x - 6;
                                var x0 = clipScrub.width * clipScrub.f0;
                                var x1 = clipScrub.width * clipScrub.f1;
                                clipSheet.dragEnd = Math.abs(mx - x0) <= Math.abs(mx - x1) ? "start" : "end";
                                var sec = secAt(mx);
                                if (clipSheet.dragEnd === "start") {
                                    clipSheet.cStart = Math.max(0, Math.min(clipSheet.cEnd - clipSheet.minLen, sec));
                                    clipSheet.previewPos = clipSheet.cStart;
                                } else {
                                    clipSheet.cEnd = Math.min(clipSheet.total, Math.max(clipSheet.cStart + clipSheet.minLen, sec));
                                    if (clipSheet.previewPos > clipSheet.cEnd) clipSheet.previewPos = clipSheet.cStart;
                                }
                            }
                            onPositionChanged: (m) => {
                                if (!pressed || clipSheet.dragEnd === "") return;
                                var sec = secAt(m.x - 6);
                                if (clipSheet.dragEnd === "start") {
                                    clipSheet.cStart = Math.max(0, Math.min(clipSheet.cEnd - clipSheet.minLen, sec));
                                    if (clipSheet.previewPos < clipSheet.cStart) clipSheet.previewPos = clipSheet.cStart;
                                } else {
                                    clipSheet.cEnd = Math.min(clipSheet.total, Math.max(clipSheet.cStart + clipSheet.minLen, sec));
                                    if (clipSheet.previewPos > clipSheet.cEnd) clipSheet.previewPos = clipSheet.cEnd;
                                }
                            }
                            onReleased: clipSheet.dragEnd = ""
                        }
                    }
                    // ghi chú nhỏ về fade mượt
                    Text {
                        x: 24; y: 170; width: parent.width - 48
                        wrapMode: Text.WordWrap
                        text: win.tr("khi phát thật, đoạn cắt sẽ tự mờ nhẹ 1.5 giây ở hai đầu để chuyển bài êm như thu băng.",
                                     "when played, clips gently fade 1.5s in and out for smooth tape transitions.")
                        font.family: win.handFont; font.pixelSize: 13
                        color: Qt.rgba(0.2, 0.15, 0.11, 0.58)
                    }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 24
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                        spacing: 22
                        SlipAction {
                            visible: clipSheet.dirty
                            label: win.tr("lấy cả bài", "use full song"); danger: true
                            onClicked: {
                                if (!clipSheet.s) return;
                                clipSheet.cStart = 0;
                                clipSheet.cEnd = clipSheet.s.dur;
                                clipSheet.previewPos = 0;
                            }
                        }
                        SlipAction {
                            label: win.tr("giữ đoạn này", "keep this clip")
                            big: true
                            onClicked: {
                                if (!clipSheet.s) return;
                                recList.setProperty(win.recSel, "clipStart", clipSheet.cStart);
                                recList.setProperty(win.recSel, "clipEnd", clipSheet.cEnd);
                                if (clipSheet.s.pinAt >= 0 && (clipSheet.s.pinAt < clipSheet.cStart || clipSheet.s.pinAt > clipSheet.cEnd)) {
                                    recList.setProperty(win.recSel, "pinAt", Math.max(clipSheet.cStart, Math.min(clipSheet.cEnd, clipSheet.s.pinAt)));
                                }
                                win.recRev++;
                                win.recPanel = "";
                                win.recSel = -1;
                            }
                        }
                    }
                }
            }
        }

        // ---- tờ thẻ trong hộp giày bay ra giữa màn, xung quanh tối lại để chọn cuộn; xong thì bay về hộp ----
        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.62 * shoeBox.fly * (win.cardAway ? 0 : 1)
            Behavior on opacity { NumberAnimation { duration: 180 } }
            visible: opacity > 0
            MouseArea { anchors.fill: parent; enabled: shoeBox.fly > 0.5; onClicked: win.boxOpen = false }
        }
        Item {
            id: boxOverlay
            // lúc còn trong hộp: chỉ thấy phần nhô khỏi miệng hộp; ra hẳn rồi thì bỏ cắt
            width: parent.width
            height: shoeBox.fly > 0 ? parent.height : world.y + shoeBox.rimY0
            y: 0
            clip: shoeBox.fly <= 0
            visible: shoeBox.rise > 0 && shoeBox.visible
            opacity: win.cardAway ? 0 : 1      // ẩn chứ không tắt: dòng đang kéo vẫn giữ chuột
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Item {
                id: boxCard
                readonly property int rows: Math.min(8, win.boxTapes.length)
                readonly property real s0: 0.7          // cỡ thẻ khi còn nằm trong hộp
                readonly property real s1: 1.18         // cỡ thẻ giữa màn
                readonly property real sc: s0 + (s1 - s0) * shoeBox.fly
                readonly property real riseCy: world.y + shoeBox.rimY0 - (height * s0 + 8) * shoeBox.rise + height * s0 / 2
                readonly property real cx: shoeBox.midX + (canvas.width / 2 - shoeBox.midX) * shoeBox.fly
                readonly property real cy: riseCy + (canvas.height / 2 - riseCy) * shoeBox.fly - 70 * Math.sin(Math.PI * shoeBox.fly)
                width: 300; height: 58 + rows * 32 + (win.boxTapes.length > rows ? 20 : 0)
                x: cx - width / 2; y: cy - height / 2
                scale: sc
                rotation: -1.2 + 2.0 * shoeBox.fly
                Rectangle {
                    x: 6; y: 10 + 14 * shoeBox.fly; width: parent.width; height: parent.height
                    color: "#000000"; opacity: 0.35 + 0.15 * shoeBox.fly; radius: 2
                    layer.enabled: !win.lite
                    layer.effect: MultiEffect { blurEnabled: true; blur: 0.5 + 0.4 * shoeBox.fly; blurMax: 32 }
                }
                Rectangle {
                    anchors.fill: parent
                    color: win.paper; radius: 2
                    MouseArea { anchors.fill: parent }   // bấm trên thẻ không đóng
                    // dòng kẻ thẻ mục lục: vạch đỏ dưới tiêu đề, vạch xanh nhạt cho từng dòng
                    Rectangle { x: 0; y: 46; width: parent.width; height: 1; color: Qt.rgba(0.75, 0.3, 0.25, 0.55) }
                    Text {
                        x: 18; y: 12
                        text: win.tr("trong hộp giày", "in the shoe box")
                        font.family: win.handFont; font.pixelSize: 19; color: win.ink
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 16
                        y: 20
                        text: win.tr("bấm để nghe, kéo lên kệ để đổi", "tap to play, drag to the shelf")
                        font.family: win.handFont; font.pixelSize: 12
                        color: Qt.rgba(0.2, 0.15, 0.11, 0.6)
                    }
                    // nhiều cuộn: chỉ hiện 8 dòng, lăn chuột để xem tiếp
                    Flickable {
                        id: boxList
                        x: 0; y: 48
                        width: parent.width; height: boxCard.rows * 32
                        contentHeight: win.boxTapes.length * 32
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            Repeater {
                                model: win.boxTapes
                                Item {
                                    width: boxCard.width; height: 32
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(0.35, 0.5, 0.7, 0.28) }
                                    Rectangle {
                                        x: 18; width: 7; height: 7; radius: 3.5
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: modelData.band
                                    }
                                    Text {
                                        x: 34
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 52
                                        elide: Text.ElideRight
                                        text: (win.locale === "vi" ? modelData.titleVi : modelData.titleEn) + "  ·  " + modelData.sender
                                        font.family: win.handFont; font.pixelSize: 16
                                        font.underline: rowArea.containsMouse
                                        color: rowArea.containsMouse ? win.ink : win.inkSoft
                                    }
                                    MouseArea {
                                        id: rowArea
                                        anchors.fill: parent
                                        enabled: shoeBox.fly > 0.9 || win.dragKind === "box"
                                        hoverEnabled: true
                                        preventStealing: true
                                        cursorShape: win.dragKind === "box" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                        property point p0
                                        onPressed: (m) => { p0 = Qt.point(m.x, m.y); win.dragEnded = false; }
                                        onPositionChanged: (m) => {
                                            if (!pressed) return;
                                            var q = mapToItem(wallView, m.x, m.y);
                                            if (win.dragKind === "" && Math.hypot(m.x - p0.x, m.y - p0.y) > 8) win.startDrag("box", index, q.x, q.y);
                                            else if (win.dragKind === "box") win.dragMove(q.x, q.y);
                                        }
                                        onReleased: if (win.dragKind === "box") win.endDrag()
                                        onCanceled: if (win.dragKind === "box") win.endDrag()
                                        onClicked: if (!win.dragEnded) win.takeFromBox(index)
                                    }
                                }
                            }
                        }
                    }
                    // vạch bút chì bên lề cho biết đang ở đoạn nào của danh sách dài
                    Rectangle {
                        visible: win.boxTapes.length > boxCard.rows
                        x: parent.width - 8; width: 2; radius: 1
                        y: boxList.y + boxList.visibleArea.yPosition * boxList.height
                        height: boxList.visibleArea.heightRatio * boxList.height
                        color: Qt.rgba(0.2, 0.15, 0.11, 0.4)
                    }
                    Text {
                        visible: win.boxTapes.length > boxCard.rows
                        anchors.right: parent.right; anchors.rightMargin: 18
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                        text: win.tr("lăn xuống còn nữa", "scroll for more")
                        font.family: win.handFont; font.pixelSize: 12
                        color: Qt.rgba(0.2, 0.15, 0.11, 0.6)
                    }
                }
            }
        }

        // ---- hạt phim và tối góc: gom ảnh render với chữ QML về cùng một tấm ảnh ----
        Image {
            id: grain
            x: -64; y: -64
            width: parent.width + 128; height: parent.height + 128
            source: "tex/grain.png"
            fillMode: Image.Tile
            opacity: 0.05
            smooth: false
        }
        Timer {
            interval: 90; repeat: true
            running: !win.lite
            onTriggered: { grain.x = -Math.floor(Math.random() * 64); grain.y = -Math.floor(Math.random() * 64); }
        }
        Image { anchors.fill: parent; source: "tex/vignette.png"; smooth: true }

        // ---- bảng thử (chỉ có trong demo), thu gọn mặc định ----
        Rectangle {
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 16
            width: 196
            height: panelCol.implicitHeight + 24
            radius: 12
            color: Qt.rgba(0.07, 0.05, 0.03, 0.85)
            border.width: 1; border.color: win.accentA(0.28)
            Column {
                id: panelCol
                anchors.fill: parent; anchors.margins: 12
                spacing: 6
                Text {
                    text: win.panelOpen ? win.tr("Thu bảng thử", "Hide test panel") : win.tr("Bảng thử", "Test panel")
                    font.family: "Inter"; font.pixelSize: 12; font.weight: Font.DemiBold
                    color: win.text2
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: win.panelOpen = !win.panelOpen }
                }
                Column {
                    spacing: 6
                    visible: win.panelOpen
                    DemoBtn { label: win.tr("Thu băng tặng bạn", "Record a tape for a friend"); onClicked: win.startRecord() }
                    DemoBtn { label: win.tr("Điền sẵn 6 bài", "Fill in 6 songs"); onClicked: { if (win.mode !== "record") win.startRecord(); win.recFill(6, true); } }
                    DemoBtn { label: win.tr("Lời nhắn ngắn", "Short note"); onClicked: win.demoNote("short") }
                    DemoBtn { label: win.tr("Lời nhắn vừa", "Medium note"); onClicked: win.demoNote("medium") }
                    DemoBtn { label: win.tr("Lời nhắn 200 từ", "200-word note"); onClicked: win.demoNote("long") }
                    DemoBtn { label: win.tr("Tới cuối bài này", "Jump to song end"); onClicked: { if (win.mode !== "listen") win.openTape(win.tapeIdx); win.playing = true; win.pos = Math.max(win.pos, win.tracks[win.trackIdx].dur - 1.5); } }
                    DemoBtn { label: win.tr("Nghe lại từ đầu", "Restart tape"); onClicked: win.restart() }
                    DemoBtn {
                        label: win.demoSpeed > 1 ? win.tr("Tốc độ thường", "Normal speed") : win.tr("Tua nhanh 10 lần", "Fast-forward x10")
                        onClicked: win.demoSpeed = win.demoSpeed > 1 ? 1 : 10
                    }
                    DemoBtn {
                        label: win.dataSet === "full" ? win.tr("Tường: đủ dữ liệu", "Wall: full data")
                               : win.dataSet === "some" ? win.tr("Tường: ít dữ liệu", "Wall: little data")
                               : win.tr("Tường: người mới", "Wall: new user")
                        onClicked: win.loadData(win.dataSet === "full" ? "some" : (win.dataSet === "some" ? "none" : "full"))
                    }
                    DemoBtn {
                        label: win.tr("Cuộn mới hết hạn, gửi trả", "Expire a new tape")
                        onClicked: { for (var i = 0; i < shelf.count; i++) if (shelf.get(i).isNew && !shelf.get(i).returned) { win.expire(i); break; } }
                    }
                    DemoBtn { label: win.locale === "vi" ? "English" : "Tiếng Việt"; onClicked: win.locale = (win.locale === "vi" ? "en" : "vi") }
                    DemoBtn { label: win.lite ? win.tr("Tắt chế độ nhẹ", "Lite mode off") : win.tr("Bật chế độ nhẹ", "Lite mode on"); onClicked: win.lite = !win.lite }
                }
            }
        }

        } // canvas

        // ================= thành phần vẽ =================

        // mẩu giấy nổi trên bàn thu: giấy kẻ, bóng đổ mềm, bật lên khi mở
        component PaperSlip: Item {
            id: ps
            property bool shown: false
            default property alias content: body.data
            opacity: shown ? 1 : 0
            scale: shown ? 1 : 0.94
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: win.lite ? 0 : 200 } }
            Behavior on scale { NumberAnimation { duration: win.lite ? 0 : 260; easing.type: Easing.OutCubic } }
            Rectangle {
                x: 5; y: 9; width: parent.width; height: parent.height
                color: "#000000"; opacity: 0.4
                layer.enabled: !win.lite
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.6; blurMax: 24 }
            }
            Rectangle {
                anchors.fill: parent
                color: win.paper; radius: 2
                Image { anchors.fill: parent; source: "paper_grain.png"; fillMode: Image.Tile; opacity: 0.4 }
                MouseArea { anchors.fill: parent }
            }
            Item { id: body; anchors.fill: parent }
        }

        // một lựa chọn viết tay trên phiếu: gạch chân khi trỏ, nguy hiểm thì màu đỏ son dịu
        component SlipAction: Text {
            id: sa
            property string label: ""
            property bool danger: false
            property bool big: false
            signal clicked()
            text: label
            font.family: win.handFont; font.pixelSize: big ? 20 : 17
            font.underline: saArea.containsMouse && enabled
            color: !enabled ? Qt.rgba(0.2, 0.15, 0.11, 0.35) : danger ? Qt.rgba(0.66, 0.22, 0.25, 0.9) : win.ink
            MouseArea {
                id: saArea
                anchors.fill: parent; anchors.margins: -6
                hoverEnabled: true
                enabled: sa.enabled
                cursorShape: Qt.PointingHandCursor
                onClicked: sa.clicked()
            }
        }

        // một nếp của bìa gấp; nếp sau là con của nếp trước, gập quanh mép trái
        component JPanel: Item {
            id: jp
            property int idx: 0
            readonly property real angle: idx === 0 ? 0 : 180 * (1 - Math.max(0, Math.min(1, card.unfold - (idx - 1))))
            visible: idx < card.panels
            width: card.panelW; height: card.panelH
            transform: Rotation {
                origin.x: 0; origin.y: jp.height / 2
                axis { x: 0; y: 1; z: 0 }
                angle: jp.angle
            }
            Rectangle { anchors.fill: parent; color: jp.angle > 90 ? win.paperBack : win.paper }
            Image { anchors.fill: parent; source: "paper_grain.png"; fillMode: Image.Tile; opacity: 0.45 }
            Item {
                anchors.fill: parent
                visible: jp.angle < 90
                // dải màu in sẵn trên đầu bìa, cùng màu gáy băng
                Rectangle { width: parent.width; height: 8; color: win.tapeBand }
                Rectangle { y: 10; width: parent.width; height: 2; color: win.rust; opacity: 0.6 }
                Repeater {
                    model: card.rowsPer
                    Rectangle {
                        x: card.padX - 6; width: card.textW + 12; height: 1
                        y: card.padTop + (index + 1) * card.rowH - Math.round(card.rowH * 0.2)
                        color: Qt.rgba(0.35, 0.28, 0.2, 0.16)
                    }
                }
                Item {
                    x: card.padX; y: card.padTop
                    width: card.textW; height: card.rowsPer * card.rowH
                    clip: true
                    Text {
                        y: -jp.idx * card.rowsPer * card.rowH
                        width: card.textW
                        text: win.noteText
                        wrapMode: Text.WordWrap
                        font.family: win.handFont; font.pixelSize: card.fontPx
                        lineHeightMode: Text.FixedHeight; lineHeight: card.rowH
                        color: win.ink
                    }
                }
                Text {
                    visible: jp.idx === card.panels - 1
                    anchors.right: parent.right; anchors.rightMargin: 20
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                    text: "— " + win.sender
                    font.family: win.handFont; font.pixelSize: 21
                    color: win.inkSoft
                }
            }
            // nếp gấp: tối ở mép gập, sáng dần ra
            Rectangle {
                visible: jp.idx > 0
                width: 16; height: parent.height
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0.25, 0.16, 0.08, 0.22) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
            // nếp đang lật thì bị đèn chiếu xiên, tối đi
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: 0.38 * Math.abs(Math.sin(jp.angle * Math.PI / 180))
            }
        }

        // chữ trên J-card mở phẳng. Số đo theo cm khớp make_labels.py (JC_*): đầu trang 1.5 cm,
        // dòng kẻ đầu ở 2.4 cm, cách nhau 0.9 cm. Bạn gửi viết bằng bút bi; mình đánh dấu bằng bút chì.
        component JCardText: Item {
            id: jt
            readonly property var q: win.lay.desk.jcard
            readonly property real cm: win.lay.desk.ppc
            readonly property color lead: Qt.rgba(0.17, 0.13, 0.1, 0.72)
            function lineY(r) { return (2.4 + 0.55 * r) * cm; }   // khớp JC_ROW0, JC_PITCH trong make_labels.py
            x: q.cx - q.w / 2; y: q.cy - q.h / 2
            width: q.w; height: q.h
            rotation: q.rot

            // đầu trang: tên băng, người gửi
            Text {
                x: 0.95 * cm; y: 0.08 * cm; width: parent.width - x - 0.3 * cm
                text: win.tapeTitle
                elide: Text.ElideRight
                font.family: win.handFont; font.pixelSize: 25
                color: win.ink
            }
            Text {
                x: 1.0 * cm; y: 0.72 * cm; width: parent.width - x - 0.3 * cm
                text: win.tr("từ ", "from ") + win.sender
                elide: Text.ElideRight
                font.family: win.handFont; font.pixelSize: 15
                color: win.inkSoft
            }

            // danh sách bài, mỗi bài một dòng kẻ
            Repeater {
                model: win.tracks
                Item {
                    id: row
                    readonly property bool done: win.finished || index < win.trackIdx
                    readonly property bool now: !win.finished && index === win.trackIdx
                    readonly property bool hot: win.canSeek && rowMa.containsMouse
                    x: 0; y: jt.lineY(index) - height + 3
                    width: jt.width; height: 0.55 * jt.cm
                    Text {
                        id: num
                        x: 0.5 * jt.cm; anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                        text: (index + 1) + "."
                        font.family: win.handFont; font.pixelSize: 15
                        color: win.ink
                    }
                    Text {
                        id: ttl
                        x: 1.05 * jt.cm; anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                        width: Math.min(implicitWidth, parent.width - x - 1.3 * jt.cm)
                        text: modelData.title
                        elide: Text.ElideRight
                        font.family: win.handFont; font.pixelSize: 15
                        font.underline: row.hot
                        color: row.hot ? "#0f1c4d" : win.ink
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 0.4 * jt.cm
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                        text: win.fmt(modelData.dur)
                        font.family: win.handFont; font.pixelSize: 12
                        color: win.inkSoft
                    }
                    // bút chì: nghe rồi thì gạch một nét
                    Rectangle {
                        visible: row.done
                        x: ttl.x - 4; y: ttl.y + ttl.height * 0.58
                        width: ttl.width + 8; height: 1.6; radius: 1
                        rotation: -1.5 + index
                        color: jt.lead
                    }
                    // bài đang nghe: dấu móc bút chì ở lề, nét chì chạy dọc dòng kẻ theo tiến độ
                    Shape {
                        visible: row.now
                        x: 0.14 * jt.cm; y: parent.height - 13
                        width: 10; height: 10
                        ShapePath {
                            strokeColor: jt.lead; strokeWidth: 1.8
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                            startX: 1; startY: 1
                            PathLine { x: 8; y: 5 }
                            PathLine { x: 1; y: 9 }
                        }
                    }
                    Rectangle {
                        id: seekFill
                        visible: row.now
                        x: 0.5 * jt.cm; y: parent.height - 4
                        width: (parent.width - 0.9 * jt.cm) * Math.min(1, win.pos / modelData.dur)
                        height: win.canSeek && row.hot ? 2.4 : 1.8; radius: 1
                        color: win.canSeek ? win.ink : jt.lead
                    }
                    // đầu chấm mực nhỏ ở mũi vạch tiến độ khi cuộn đã mở khóa tua
                    Rectangle {
                        visible: row.now && win.canSeek
                        x: seekFill.x + seekFill.width - width / 2
                        y: seekFill.y + seekFill.height / 2 - height / 2
                        width: row.hot ? 8 : 6; height: width; radius: width / 2
                        color: win.ink
                    }
                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        enabled: win.mode === "listen" && win.fly >= 1 && !win.reading && win.canSeek
                        hoverEnabled: true
                        cursorShape: row.now ? Qt.SizeHorCursor : Qt.PointingHandCursor
                        function seekAt(mx) {
                            var x0 = 0.5 * jt.cm, w = row.width - 0.9 * jt.cm;
                            var frac = Math.max(0, Math.min(1, (mx - x0) / w));
                            win.seekTrack(index, frac * modelData.dur);
                        }
                        onPressed: (m) => {
                            if (row.now) seekAt(m.x);
                            else win.seekTrack(index, 0);
                        }
                        onPositionChanged: (m) => {
                            if (pressed && row.now) seekAt(m.x);
                        }
                    }
                }
            }

            // ghi chú bút chì của mình ở các dòng trống
            Text {
                x: 0.5 * jt.cm; y: jt.lineY(10) - height + 1
                width: parent.width - 3.0 * jt.cm
                elide: Text.ElideRight
                text: win.finished ? win.tr("nghe hết rồi!", "all done!")
                                   : win.playing ? win.tr("đang chạy", "playing")
                                                 : win.tr("đang dừng", "paused")
                font.family: win.handFont; font.pixelSize: 15
                color: jt.lead
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 0.4 * jt.cm
                y: jt.lineY(10) - height + 1
                text: win.fmt(win.elapsed) + " / " + win.fmt(win.totalDur)
                font.family: win.handFont; font.pixelSize: 13
                color: jt.lead
            }
            Text {
                x: 0.5 * jt.cm; y: jt.lineY(11) - height + 1
                width: parent.width - 0.9 * jt.cm
                elide: Text.ElideRight
                text: win.finished ? win.tr("chạm cuộn băng để nghe lại · bấm bài để tua", "tap the tape to replay · click a song to seek")
                                   : win.playing ? win.tr("chạm cuộn băng để dừng", "tap the tape to pause")
                                                 : win.tr("chạm cuộn băng để nghe tiếp", "tap the tape to carry on")
                font.family: win.handFont; font.pixelSize: 13
                color: jt.lead
            }
            Text {
                x: 0.5 * jt.cm; y: jt.lineY(12) - height + 1
                width: parent.width - 0.9 * jt.cm
                elide: Text.ElideRight
                text: win.finished ? win.tr(win.sender + " sẽ biết là mình nghe xong", win.sender + " will know you finished")
                                   : win.canSeek ? win.tr("bấm tên bài hoặc kéo vạch chì để tua", "click a song or drag the line to seek")
                                                 : win.tr("lần đầu nghe thì không tua được", "first listen plays straight through")
                font.family: win.handFont; font.pixelSize: 13
                color: win.canSeek && !win.finished ? win.ink : jt.lead
            }
            Text {
                x: 0.5 * jt.cm; y: jt.lineY(13) - height + 1
                width: parent.width - 0.9 * jt.cm
                elide: Text.ElideRight
                text: win.boxPick >= 0 ? win.tr("nghe xong thì gấp hộp lại, cất về hộp giày", "done? close the case to put it back in the box")
                                         : win.tr("nghe xong thì gấp hộp lại, cất lên kệ", "done? close the case to shelve it")
                font.family: win.handFont; font.pixelSize: 13
                color: caseArea.containsMouse ? win.ink : jt.lead
            }
        }

        // hộp băng tách khỏi kệ: ảnh cắt sẵn bằng make_cutouts.py, giống hệt lúc đứng trên kệ
        component CaseCut: Item {
            id: cc
            property int idx: 0
            property string kind: ""          // "" hộp trần | "w" còn màng | "o" màng để lâu
            property bool showText: true
            property int art: idx               // cuộn nào: khác ô thì dùng ảnh cut<ô>_a<art>
            property string title
            property string who
            readonly property var c: win.lay.wall.cases[Math.max(0, Math.min(6, idx))]
            Image {
                anchors.fill: parent
                source: "render/cut" + cc.idx + (cc.kind !== "" ? cc.kind : (cc.art !== cc.idx ? "_a" + cc.art : "")) + ".png"
                smooth: true; mipmap: true
            }
            // chữ gáy đi theo hộp, kể cả khi hộp được phóng to lúc bay
            Item {
                width: cc.c.cut[2]; height: cc.c.cut[3]
                scale: cc.width / cc.c.cut[2]
                transformOrigin: Item.TopLeft
                visible: cc.showText
                SpineText {
                    x: cc.c.spine[0] - cc.c.cut[0]; y: cc.c.spine[1] - cc.c.cut[1]
                    width: cc.c.spine[2] - cc.c.spine[0]; height: cc.c.spine[3] - cc.c.spine[1]
                    title: cc.title
                    who: cc.who
                }
            }
        }

        // chữ viết tay trên gáy bìa: xoay dọc, nằm dưới dải màu
        component SpineText: Item {
            id: st
            property string title
            property string who
            Item {
                x: st.width / 2 - width / 2
                // chữ nằm gọn giữa dải màu và chân hộp (24%..90% chiều cao gáy), không tràn ra khỏi gáy
                y: st.height * 0.57 - height / 2
                width: st.height * 0.66; height: st.width - 2
                rotation: -90
                transformOrigin: Item.Center
                clip: true
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    spacing: -4
                    Text {
                        width: parent.width
                        text: st.title
                        elide: Text.ElideRight
                        font.family: win.handFont; font.pixelSize: 12
                        color: win.ink
                    }
                    Text {
                        width: parent.width
                        text: st.who
                        elide: Text.ElideRight
                        font.family: win.handFont; font.pixelSize: 9
                        color: win.inkSoft
                    }
                }
            }
        }

        // chữ trên một mẩu giấy đã render: đặt theo khung xoay lấy từ layout.js
        component WallText: Item {
            id: wt
            property string k
            property string text: ""
            property real size: 15
            property real pad: 10
            property string family: win.handFont
            property color color: win.ink
            readonly property var q: win.lay.wall.texts[k]
            x: q.cx - q.w / 2; y: q.cy - q.h / 2
            width: q.w; height: q.h
            rotation: q.rot
            Text {
                anchors.centerIn: parent
                width: parent.width - wt.pad
                visible: wt.text !== ""
                horizontalAlignment: Text.AlignHCenter
                text: wt.text
                elide: Text.ElideRight
                font.family: wt.family; font.pixelSize: wt.size
                color: wt.color
            }
        }

        component TapePiece: Image {
            property string src
            source: src
            width: 150; height: 44
            opacity: 0.9
            layer.enabled: !win.lite
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowOpacity: 0.35; shadowBlur: 0.25
                shadowHorizontalOffset: 2; shadowVerticalOffset: 3
            }
        }

        component DemoBtn: Rectangle {
            id: db
            property string label
            signal clicked()
            width: 172; height: 30; radius: 8
            color: dbArea.containsMouse ? win.accentA(0.22) : win.accentA(0.12)
            border.width: 1; border.color: win.accentA(dbArea.containsMouse ? 0.5 : 0.26)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 10
                text: db.label
                font.family: "Inter"; font.pixelSize: 12
                color: win.text1
            }
            MouseArea { id: dbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: db.clicked() }
        }

        // ---- chụp màn hình tự động cho người duyệt ----
        Timer {
            id: shotTimer
            interval: Number(Quickshell.env("NUTSTY_DEMO_DELAY") || "3200")
            onTriggered: {
                canvas.grabToImage(function(r) {
                    r.saveToFile(Quickshell.env("NUTSTY_DEMO_SHOT"));
                    Qt.quit();
                });
            }
        }
        // NUTSTY_DEMO_ACT_AT=ms: làm thao tác kéo thả trễ (dragswapanim | dragmoveanim | dragboxanim | boxanim), chụp giữa hoạt cảnh
        Timer {
            id: actTimer
            interval: Number(Quickshell.env("NUTSTY_DEMO_ACT_AT") || "0")
            onTriggered: {
                var st = Quickshell.env("NUTSTY_DEMO_STATE"), cs = win.lay.wall.cases;
                var cxs = function(j) { return cs[j].cut[0] + cs[j].cut[2] / 2; }, cy = cs[0].cut[1] + 40;
                if (st === "dragmoveanim") { win.startDrag("shelf", 5, cxs(5), cy); win.dragMove(cxs(2), cy); }
                else if (st === "dragswapanim") { win.boxOpen = true; win.startDrag("box", 0, cxs(3) + 30, cy - 60); win.endDrag(); }
                else if (st === "dragboxanim") { var r = win.lay.wall.shoe.body; win.startDrag("shelf", 5, r[0] + r[2] / 2, r[1] + 10); win.endDrag(); }
                else if (st === "boxanim") win.boxOpen = true;
            }
        }
        Component.onCompleted: {
            loadData(Quickshell.env("NUTSTY_DEMO_DATA") || "full");
            if (Quickshell.env("NUTSTY_DEMO_EMPTY") !== "") emptyMsgIdx = Number(Quickshell.env("NUTSTY_DEMO_EMPTY")) % 3;
            var st = Quickshell.env("NUTSTY_DEMO_STATE") || "";
            var shot = Quickshell.env("NUTSTY_DEMO_SHOT") || "";
            if (Quickshell.env("NUTSTY_DEMO_LANG") === "en") locale = "en";
            if (st === "manynew") {
                for (var mi = 0; mi < Math.min(4, shelf.count); mi++) {
                    shelf.setProperty(mi, "isNew", true);
                    shelf.setProperty(mi, "daysLeft", mi === 1 ? 2 : (mi === 2 ? 3 : 8));
                }
            }
            else if (st === "short" || st === "medium" || st === "long") demoNote(st);
            else if (st === "pinned") { openTape(0); pos = pinned.at + 1; }
            else if (st === "end") { openTape(0); trackIdx = tracks.length - 1; advance(); }
            else if (st === "at") { openTape(0); flyAnim.complete(); var tg = Number(Quickshell.env("NUTSTY_DEMO_FLY") || "0.5") * totalDur; var k = 0; while (k < tracks.length - 1 && tg >= tracks[k].dur) { tg -= tracks[k].dur; k++; } trackIdx = k; pos = tg; playing = Quickshell.env("NUTSTY_DEMO_PLAY") === "1"; }
            else if (st === "front") { openTape(0); trackIdx = 1; pos = 8; }
            else if (st === "listenseek") { openTape(2); flyAnim.complete(); seekTrack(3, 86); playing = false; }
            else if (st === "hover") hoverIdx = 2;
            else if (st === "box") boxOpen = true;
            else if (st === "boxplay") takeFromBox(1);
            else if (st === "tipmid") { var ci = Number(Quickshell.env("NUTSTY_DEMO_IDX") || "2"); caseRep.itemAt(ci).tip = Number(Quickshell.env("NUTSTY_DEMO_FLY") || "0.5"); }
            else if (st === "boxmid") shoeBox.t = Number(Quickshell.env("NUTSTY_DEMO_FLY") || "0.45");
            else if (st === "returned") expire(1);
            else if (st === "endshelf") { openTape(Number(Quickshell.env("NUTSTY_DEMO_IDX") || "0")); flyAnim.complete(); trackIdx = tracks.length - 1; advance(); backToShelf(); }
            else if ((st.indexOf("drag") === 0 || st === "boxanim") && Quickshell.env("NUTSTY_DEMO_ACT_AT")) actTimer.start();
            else if (st.indexOf("drag") === 0) {
                // dragbox: cầm cuộn hộp giày lơ lửng trên ô 3 | dragshelf: kéo ô 5 sang ô 2 | dragtobox: ô 5 tới hộp giày
                // dropped: thả cuộn hộp giày vào ô 3
                var cs = lay.wall.cases, cxs = function(j) { return cs[j].cut[0] + cs[j].cut[2] / 2; }, cy = cs[0].cut[1] + 40;
                if (st === "dragbox" || st === "dragdrop") { boxOpen = true; startDrag("box", 0, cxs(3), cy); if (st === "dragdrop") endDrag(); }
                else if (st === "dragshelf") startDrag("shelf", 5, cxs(2) + 4, cy);
                else if (st === "dragtobox") { var r = lay.wall.shoe.body; startDrag("shelf", 5, r[0] + r[2] / 2, r[1] + 10); }
            }
            else if (st.indexOf("rec") === 0) {
                // record: bàn trống | recordfull: 6 bài | recpick: tờ chọn bài | recletter: viết thư | recpin: ghim giây | recsent: đã gửi
                startRecord(); world.y = -780;
                if (st !== "record") recFill(st === "recpick" ? 3 : 6, st !== "recpick");
                if (st === "recpick") recPanel = "picker";
                else if (st === "recletter") { recSel = 1; recPanel = "letter"; }
                else if (st === "recpin") { recSel = 2; pinNote.at = 74; recPanel = "pin"; }
                else if (st === "recpinplay") { recSel = 2; pinNote.at = 74; pinNote.previewPos = 74; pinNote.previewing = true; recPanel = "pin"; }
                else if (st === "recsong") { recSel = 3; recPanel = "song"; }
                else if (st === "recclip") { recFill(5, true); recList.setProperty(1, "clipStart", 72); recList.setProperty(1, "clipEnd", 117); recRev++; clipSheet.openFor(1); }
                else if (st === "rechover") { recFill(5, false); recList.setProperty(0, "clipStart", 45); recList.setProperty(0, "clipEnd", 98); recRev++; recHoverRow = 1; recHoverAct = "clip"; }
                else if (st === "recfriends") recPanel = "friends";
                else if (st === "recsent") recSent = "sent";
                else if (st === "recwrite") { recFill(4, false); recWriteT.start(); }
            }
            else if (st === "fly") { openTape(1); flyAnim.stop(); fly = Number(Quickshell.env("NUTSTY_DEMO_FLY") || "0.5"); world.y = -390; }
            if (shot) shotTimer.start();
        }
    }
}
