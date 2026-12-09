.pragma library
// Viết tay một dòng chữ theo cách của Tegaki (github.com/KurtGokhan/tegaki, packages/generator/src/processing):
// ảnh chữ -> bào mỏng còn xương 1 px (Zhang-Suen) -> lần xương thành nét -> thứ tự viết -> thời gian từng nét.
// Khác Tegaki: làm lúc chạy trên đúng dòng chữ QML sắp hiện (không dựng sẵn font nét), nên tên bài nào cũng viết được.

var DRAW_SPEED = 150     // px/giây khi ngòi chạm giấy (toạ độ 1x)
var HOP_BASE = 0.05      // giây nhấc bút tối thiểu giữa hai nét
var HOP_SPEED = 520      // px/giây khi nhấc bút lướt sang nét khác
var MASK_W = 4.4         // bề dày mặt nạ quanh xương nét: dày hơn nét thật để lộ trọn chữ

function thin(b, w, h, x0, y0, x1, y1) {
    // Zhang-Suen: bóc dần viền cho tới khi chỉ còn xương
    var minX = Math.max(1, x0 !== undefined ? x0 : 1);
    var minY = Math.max(1, y0 !== undefined ? y0 : 1);
    var maxX = Math.min(w - 2, x1 !== undefined ? x1 : w - 2);
    var maxY = Math.min(h - 2, y1 !== undefined ? y1 : h - 2);
    var changed = true, del = [];
    function at(x, y) { return x < 0 || y < 0 || x >= w || y >= h ? 0 : b[y * w + x]; }
    for (var it = 0; changed && it < 40; it++) {
        changed = false;
        for (var pass = 0; pass < 2; pass++) {
            del.length = 0;
            for (var y = minY; y <= maxY; y++) {
                for (var x = minX; x <= maxX; x++) {
                    if (!b[y * w + x]) continue;
                    var p2 = at(x, y - 1), p3 = at(x + 1, y - 1), p4 = at(x + 1, y), p5 = at(x + 1, y + 1),
                        p6 = at(x, y + 1), p7 = at(x - 1, y + 1), p8 = at(x - 1, y), p9 = at(x - 1, y - 1);
                    var B = p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9;
                    if (B < 2 || B > 6) continue;
                    var A = (!p2 && p3) + (!p3 && p4) + (!p4 && p5) + (!p5 && p6) + (!p6 && p7) + (!p7 && p8) + (!p8 && p9) + (!p9 && p2);
                    if (A !== 1) continue;
                    if (pass === 0 ? (p2 * p4 * p6 || p4 * p6 * p8) : (p2 * p4 * p8 || p2 * p6 * p8)) continue;
                    del.push(y * w + x);
                }
            }
            for (var k = 0; k < del.length; k++) b[del[k]] = 0;
            if (del.length) changed = true;
        }
    }
    return b;
}

var NB = [[1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0], [-1, -1], [0, -1], [1, -1]];

function nbrs(b, w, h, i) {
    var x = i % w, y = (i - x) / w, out = [];
    for (var k = 0; k < 8; k++) {
        var nx = x + NB[k][0], ny = y + NB[k][1];
        if (nx >= 0 && ny >= 0 && nx < w && ny < h && b[ny * w + nx]) out.push(ny * w + nx);
    }
    return out;
}

// lần một mảnh xương liền thành các nét: bắt đầu ở đầu mút bên trái, đi tiếp theo hướng ít đổi nhất;
// hết đường thì nhấc bút sang đầu mút chưa đi gần nhất (như Tegaki: entry bên trái, rồi nét gần nhất)
function traceComp(b, w, h, px, seen) {
    var strokes = [], left = px.length;
    function deg(i) { return nbrs(b, w, h, i).length; }
    function pickStart(fx, fy) {
        var best = -1, bs = 1e9;
        for (var k = 0; k < px.length; k++) {
            var i = px[k];
            if (seen[i]) continue;
            var x = i % w, y = (i - x) / w;
            var s = fx === null ? x * 4 + y : Math.abs(x - fx) + Math.abs(y - fy);
            if (deg(i) === 1) s -= 6;            // ưu tiên đầu mút
            if (s < bs) { bs = s; best = i; }
        }
        return best;
    }
    var fx = null, fy = null;
    while (left > 0) {
        var cur = pickStart(fx, fy);
        if (cur < 0) break;
        var st = [cur], dx = 0, dy = 0;
        seen[cur] = 1; left--;
        for (;;) {
            var nb = nbrs(b, w, h, cur), nx = -1, sc = -1e9;
            var cx = cur % w, cy = (cur - cx) / w;
            for (var k = 0; k < nb.length; k++) {
                if (seen[nb[k]]) continue;
                var x = nb[k] % w, y = (nb[k] - x) / w, ddx = x - cx, ddy = y - cy;
                var s = (ddx * dx + ddy * dy) - 0.3 * (Math.abs(ddx) + Math.abs(ddy) - 1);
                if (s > sc) { sc = s; nx = nb[k]; }
            }
            if (nx < 0) break;
            var x2 = nx % w, y2 = (nx - x2) / w;
            dx = dx * 0.6 + (x2 - cx); dy = dy * 0.6 + (y2 - cy);
            cur = nx; seen[cur] = 1; left--; st.push(cur);
        }
        fx = cur % w; fy = (cur - fx) / w;
        strokes.push(st);
    }
    return strokes;
}

function build(img, w, h, sc, base, cal) {
    var d = img.data, b = new Uint8Array(w * h);
    var sumW = 0, sumX = 0, sumY = 0;
    var ix0 = w, iy0 = h, ix1 = -1, iy1 = -1;
    for (var y = 0; y < h; y++) {
        var row = y * w;
        for (var x = 0; x < w; x++) {
            var idx = row + x, p = idx * 4, a = d[p + 3];
            if (a === 0) continue;
            var r = d[p], g = d[p + 1], bl = d[p + 2];
            if (cal && r > 180 && g < 60 && bl < 60) {
                var wt = a / 255;
                sumW += wt; sumX += (x + 0.5) * wt; sumY += (y + 0.5) * wt;
                continue;
            }
            if (a > 110 && (!cal || r < 80)) {
                b[idx] = 1;
                if (x < ix0) ix0 = x; if (x > ix1) ix1 = x;
                if (y < iy0) iy0 = y; if (y > iy1) iy1 = y;
            }
        }
    }
    var effSx = sc, effSy = sc, padY = cal && cal.padY ? cal.padY : 0;
    if (cal && sumW > 0) {
        effSx = (sumX / sumW) / cal.cx;
        effSy = (sumY / sumW) / cal.cy;
    }
    var effSc = (effSx + effSy) / 2;
    if (ix1 < ix0) return { strokes: [], lens: [], tl: [], T: 0.3 };
    thin(b, w, h, ix0, iy0, ix1, iy1);
    // các mảnh xương liền nhau
    var lab = new Int32Array(w * h), comps = [];
    for (y = iy0; y <= iy1; y++) {
        row = y * w;
        for (x = ix0; x <= ix1; x++) {
            var i = row + x;
            if (!b[i] || lab[i]) continue;
            var q = [i], px = [], x0 = 1e9, x1 = -1, y0 = 1e9, y1 = -1;
            lab[i] = comps.length + 1;
            while (q.length) {
                var c = q.pop(), cx = c % w, cy = (c - cx) / w;
                px.push(c);
                if (cx < x0) x0 = cx; if (cx > x1) x1 = cx; if (cy < y0) y0 = cy; if (cy > y1) y1 = cy;
                var nb = nbrs(b, w, h, c);
                for (var k = 0; k < nb.length; k++) if (!lab[nb[k]]) { lab[nb[k]] = comps.length + 1; q.push(nb[k]); }
            }
            comps.push({ px: px, x0: x0, x1: x1, y0: y0, y1: y1, cx: (x0 + x1) / 2 });
        }
    }
    // dấu thanh, dấu mũ, chấm: mảnh nhỏ, viết sau thân chữ của từ chứa nó (Tegaki: dot priority)
    var asc = base * effSc, bodies = [], marks = [];
    for (k = 0; k < comps.length; k++) {
        var cp = comps[k];
        (cp.y1 - cp.y0 < asc * 0.34 && cp.x1 - cp.x0 < asc * 0.6 ? marks : bodies).push(cp);
    }
    bodies.sort(function (a, b2) { return a.x0 - b2.x0; });
    marks.sort(function (a, b2) { return a.cx - b2.cx; });
    var words = [];
    for (k = 0; k < bodies.length; k++) {
        var wd = words[words.length - 1];
        if (wd && bodies[k].x0 - wd.x1 < asc * 0.32) { wd.b.push(bodies[k]); wd.x1 = Math.max(wd.x1, bodies[k].x1); }
        else words.push({ b: [bodies[k]], m: [], x0: bodies[k].x0, x1: bodies[k].x1 });
    }
    for (k = 0; k < marks.length; k++) {
        var best = 0, bd = 1e9;
        for (var j = 0; j < words.length; j++) {
            var dd = marks[k].cx < words[j].x0 ? words[j].x0 - marks[k].cx : marks[k].cx > words[j].x1 ? marks[k].cx - words[j].x1 : 0;
            if (dd < bd) { bd = dd; best = j; }
        }
        if (words.length) words[best].m.push(marks[k]); else words.push({ b: [], m: [marks[k]] });
    }
    var order = [];
    for (k = 0; k < words.length; k++) order = order.concat(words[k].b, words[k].m);

    // nét -> toạ độ 1x, thưa điểm và làm mượt cho ngòi đi êm
    var seen = new Uint8Array(w * h), strokes = [], lens = [];
    var step = Math.max(1, Math.round(effSc * 0.65));
    for (k = 0; k < order.length; k++) {
        var raw = traceComp(b, w, h, order[k].px, seen);
        for (j = 0; j < raw.length; j++) {
            var r = raw[j];
            if (r.length < 3 && order[k].px.length > 4) continue;   // vụn xương ở chỗ giao nét
            var pts = [];
            for (var m = 0; m < r.length; m += step) pts.push([((r[m] % w) + 0.5) / effSx, (Math.floor(r[m] / w) + 0.5) / effSy - padY]);
            var last = r[r.length - 1];
            pts.push([((last % w) + 0.5) / effSx, (Math.floor(last / w) + 0.5) / effSy - padY]);
            if (pts.length === 1) pts.push([pts[0][0] + 0.4, pts[0][1] + 0.3]);
            var flat = [], ln = [0];
            for (m = 0; m < pts.length; m++) {
                var a0 = pts[Math.max(0, m - 1)], a2 = pts[Math.min(pts.length - 1, m + 1)];
                var sx = m === 0 || m === pts.length - 1 ? pts[m][0] : (a0[0] + 2 * pts[m][0] + a2[0]) / 4;
                var sy = m === 0 || m === pts.length - 1 ? pts[m][1] : (a0[1] + 2 * pts[m][1] + a2[1]) / 4;
                if (m > 0) ln.push(ln[m - 1] + Math.hypot(sx - flat[flat.length - 2], sy - flat[flat.length - 1]));
                flat.push(sx, sy);
            }
            strokes.push(flat);
            lens.push(ln);
        }
    }

    // dòng thời gian: nét (chạm giấy) xen kẽ lượt nhấc bút
    var tl = [], t = 0;
    var bx0 = 1e9, by0 = 1e9, bx1 = -1e9, by1 = -1e9;
    for (k = 0; k < strokes.length; k++) {
        var st = strokes[k];
        for (m = 0; m < st.length; m += 2) {
            if (st[m] < bx0) bx0 = st[m]; if (st[m] > bx1) bx1 = st[m];
            if (st[m + 1] < by0) by0 = st[m + 1]; if (st[m + 1] > by1) by1 = st[m + 1];
        }
        if (k > 0) {
            var pa = strokes[k - 1], pb = strokes[k];
            var ax = pa[pa.length - 2], ay = pa[pa.length - 1], bx = pb[0], by = pb[1];
            var dt = HOP_BASE + Math.hypot(bx - ax, by - ay) / HOP_SPEED;
            tl.push({ hop: true, t0: t, t1: t + dt, ax: ax, ay: ay, bx: bx, by: by });
            t += dt;
        }
        var L = lens[k][lens[k].length - 1];
        var dur = Math.max(0.04, L / DRAW_SPEED);
        tl.push({ s: k, t0: t, t1: t + dur });
        t += dur;
    }
    return { strokes: strokes, lens: lens, tl: tl, T: Math.max(0.3, t), bx0: bx0, by0: by0, bx1: bx1, by1: by1 };
}

// tô các nét đã viết tới thời điểm t (mặt nạ lộ chữ)
function paint(c, P, t, ox, oy) {
    c.lineWidth = MASK_W;
    c.lineCap = "round";
    c.lineJoin = "round";
    c.strokeStyle = "#ffffff";
    c.fillStyle = "#ffffff";
    for (var i = 0; i < P.tl.length; i++) {
        var e = P.tl[i];
        if (e.hop) continue;
        if (e.t0 > t) break;
        var st = P.strokes[e.s], ln = P.lens[e.s], L = ln[ln.length - 1];
        var upto = e.t1 <= t ? L : L * (t - e.t0) / (e.t1 - e.t0);
        c.beginPath();
        c.moveTo(st[0] + ox, st[1] + oy);
        for (var k = 1; k < ln.length; k++) {
            if (ln[k] <= upto) { c.lineTo(st[2 * k] + ox, st[2 * k + 1] + oy); continue; }
            var f = (upto - ln[k - 1]) / (ln[k] - ln[k - 1]);
            c.lineTo(st[2 * k - 2] + (st[2 * k] - st[2 * k - 2]) * f + ox, st[2 * k - 1] + (st[2 * k + 1] - st[2 * k - 1]) * f + oy);
            break;
        }
        if (ln.length === 1 || L < 0.6) c.lineTo(st[0] + ox + 0.3, st[1] + oy + 0.3);
        c.stroke();
    }
}

// cùng vùng như paint() nhưng thành đường cắt (clip) gồm các dải chữ nhật ngang rời nhau theo từng hàng 0.5 px.
// QQuickContext2D::clip() trên Qt 6 luôn dùng OddEvenFill (bỏ qua fillRule = Qt.WindingFill), nên chấm tròn
// chồng nhau sẽ tự khoét rỗng nét chữ. Raster hoá ra lưới bit rồi gom thành các hình chữ nhật rời nhau đảm bảo
// không bao giờ chồng mép, chữ lộ ra đặc khít hệt Text QML thật.
function clipPath(c, P, t, ox, oy) {
    c.beginPath();
    if (!P || !P.strokes.length || t <= 0) {
        c.rect(0, 0, 0, 0);
        c.clip();
        return;
    }
    var G = 2;                          // 0.5 px logic mỗi ô lưới
    var r = MASK_W / 2, rg = Math.ceil(r * G), r2 = (r * G) * (r * G);
    var pad = Math.ceil(r) + 1;
    var gx0 = Math.floor(P.bx0 - pad), gy0 = Math.floor(P.by0 - pad);
    var gw = Math.max(1, Math.ceil((P.bx1 + pad - gx0) * G));
    var gh = Math.max(1, Math.ceil((P.by1 + pad - gy0) * G));
    var grid = P._grid;
    if (!grid || grid.length !== gw * gh) { grid = new Uint8Array(gw * gh); P._grid = grid; }
    else grid.fill(0);

    var hw = new Int32Array(2 * rg + 1);
    for (var dy = -rg; dy <= rg; dy++) {
        var rem = r2 - dy * dy;
        hw[dy + rg] = rem >= 0 ? Math.floor(Math.sqrt(rem) + 0.5) : -1;
    }
    function stamp(lx, ly) {
        var cx = Math.round((lx - gx0) * G), cy = Math.round((ly - gy0) * G);
        for (var dy2 = -rg; dy2 <= rg; dy2++) {
            var span = hw[dy2 + rg];
            if (span < 0) continue;
            var y = cy + dy2;
            if (y < 0 || y >= gh) continue;
            var x0 = Math.max(0, cx - span), x1 = Math.min(gw - 1, cx + span);
            var row = y * gw;
            for (var x = x0; x <= x1; x++) grid[row + x] = 1;
        }
    }

    var step = 0.5;
    for (var i = 0; i < P.tl.length; i++) {
        var e = P.tl[i];
        if (e.hop) continue;
        if (e.t0 > t) break;
        var st = P.strokes[e.s], ln = P.lens[e.s], L = ln[ln.length - 1];
        var upto = e.t1 <= t ? L : L * (t - e.t0) / (e.t1 - e.t0);
        var k = 1;
        for (var d = 0; d <= upto + 1e-6; d += step) {
            while (k < ln.length - 1 && ln[k] < d) k++;
            var seg = ln[k] - ln[k - 1], f = k < ln.length && seg > 0 ? Math.min(1, (d - ln[k - 1]) / seg) : 0;
            var px = k < ln.length ? st[2 * k - 2] + (st[2 * k] - st[2 * k - 2]) * f : st[0];
            var py = k < ln.length ? st[2 * k - 1] + (st[2 * k + 1] - st[2 * k - 1]) * f : st[1];
            stamp(px, py);
        }
    }

    var invG = 1 / G;
    for (var gy = 0; gy < gh; gy++) {
        var rOff = gy * gw, run = -1;
        for (var gx = 0; gx <= gw; gx++) {
            var on = gx < gw && grid[rOff + gx] === 1;
            if (on && run < 0) run = gx;
            else if (!on && run >= 0) {
                c.rect(gx0 + run * invG + ox, gy0 + gy * invG + oy, (gx - run) * invG, invG);
                run = -1;
            }
        }
    }
    c.clip();
}
