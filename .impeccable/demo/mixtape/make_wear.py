"""Vết dùng lâu năm cho render_assets.py: mặt bàn gỗ, tường vữa, vân tay trên nhựa,
giấy polaroid ngả màu, mẩu giấy vở xé. Seed cố định nên chạy lại ra y hệt.

python -I make_wear.py
Ra trong tex/:
  desk_albedo.png, desk_rough.png   gỗ 24 x 20 cm, 120 px/cm (vết cốc nước, xước, bụi, chỗ tay tì bóng lên)
  wall_albedo.png                    tường 80 x 70 cm, 30 px/cm (lỗ đinh cũ, vết giấy gỡ ra, vết keo, nứt chân chim, gạch bút chì)
  shell_smudge.png                   R = vân tay + vệt dầu, G = bụi (cho vỏ nhựa và kính cửa sổ)
  polaroid_a.png, polaroid_b.png     giấy polaroid ố mép, vết tay
  sticky_y.png, sticky_p.png         giấy note loang màu
  scrap.png                          giấy vở kẻ dòng, mép trên xé (có alpha)
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
OUT = HERE / "tex"
rng = np.random.default_rng(2003)


def fbm(h, w, octaves=5, base=4, aspect=1.0):
    """Nhiễu fractal 0..1. aspect > 1 kéo dài theo chiều ngang (thớ gỗ)."""
    acc = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        gh = base * 2 ** o + 2
        gw = int(gh * w / h / aspect) + 2
        g = rng.random((gh, gw)).astype(np.float32)
        img = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        acc += amp * (np.asarray(img, np.float32) / 255.0)
        total += amp
        amp *= 0.5
    return acc / total


def blur(a, r):
    """Làm mờ Gauss tách hai chiều (Pillow không làm mờ được ảnh float)."""
    k = np.arange(-int(r * 3) - 1, int(r * 3) + 2, dtype=np.float32)
    k = np.exp(-k ** 2 / (2 * r * r))
    k /= k.sum()
    a = np.apply_along_axis(lambda v: np.convolve(v, k, "same"), 1, a.astype(np.float32))
    return np.apply_along_axis(lambda v: np.convolve(v, k, "same"), 0, a)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def lines_mask(h, w, n, length, width, angle_mu, angle_sd, val=(80, 200)):
    m = Image.new("L", (w, h), 0)
    dr = ImageDraw.Draw(m)
    for _ in range(n):
        x0, y0 = rng.random() * w, rng.random() * h
        ln = rng.exponential(length) + length * 0.2
        a = rng.normal(angle_mu, angle_sd)
        pts = [(x0, y0)]
        for _ in range(4):
            a += rng.normal(0, 0.04)
            x0 += np.cos(a) * ln / 4
            y0 += np.sin(a) * ln / 4
            pts.append((x0, y0))
        dr.line(pts, fill=int(val[0] + rng.random() * (val[1] - val[0])), width=width)
    return np.asarray(m, np.float32) / 255


def fingerprint(size, ridge=7.0):
    """Một dấu vân tay mờ (0..1), vân bị đứt quãng như dấu thật."""
    s = size
    yy, xx = (np.mgrid[0:s, 0:s].astype(np.float32) - s / 2) / (s / 2)
    warp = (fbm(s, s, 3, 2) - 0.5) * 0.5
    r = np.sqrt((xx / 0.78) ** 2 + ((yy + 0.1 * xx ** 2) / 1.0) ** 2) + warp * 0.4
    ridges = 0.5 + 0.5 * np.sin(r * s / ridge * 2 * np.pi / 2)
    env = np.clip(1 - r, 0, 1) ** 0.8
    breakup = smoothstep(0.35, 0.65, fbm(s, s, 4, 3))
    return ridges * env * breakup


def stamp(canvas, patch, x, y, angle, gain=1.0):
    p = Image.fromarray((np.clip(patch, 0, 1) * 255).astype(np.uint8)).rotate(angle, resample=Image.BICUBIC, expand=True)
    p = np.asarray(p, np.float32) / 255 * gain
    ph, pw = p.shape
    x0, y0 = int(x - pw / 2), int(y - ph / 2)
    H, W = canvas.shape
    sx0, sy0 = max(0, -x0), max(0, -y0)
    x0c, y0c = max(0, x0), max(0, y0)
    x1c, y1c = min(W, x0 + pw), min(H, y0 + ph)
    if x1c <= x0c or y1c <= y0c:
        return
    canvas[y0c:y1c, x0c:x1c] = np.maximum(canvas[y0c:y1c, x0c:x1c], p[sy0:sy0 + y1c - y0c, sx0:sx0 + x1c - x0c])


def save_rgb(a, name):
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB").save(OUT / name)


def save_l(a, name):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "L").save(OUT / name)


# ------------------------------------------------------------------ mặt bàn
def desk(cm_w=24, cm_h=20, ppc=120):
    w, h = cm_w * ppc, cm_h * ppc
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    ycm, xcm = yy / ppc, xx / ppc
    # hai tấm ván ghép, mạch ở 1/3 trên; mỗi tấm vân lệch nhau, tông khác nhau một chút
    seam_y = h * 0.30
    board = (yy > seam_y).astype(np.float32)
    big = fbm(h, w, 3, 2, aspect=4)
    warp = (fbm(h, w, 4, 3, aspect=10) - 0.5) * 0.9 + (big - 0.5) * 0.6
    t = ycm + warp + board * 3.7 + 0.002 * (xcm - 9) ** 2
    spacing = 0.16 + 0.12 * fbm(h, w, 2, 3, aspect=8)
    f = (t / spacing) % 1.0
    late = smoothstep(0.66, 0.9, f) * (1 - smoothstep(0.92, 1.0, f))
    late = blur(late, 1.6)
    pores = smoothstep(0.6, 0.8, fbm(h, w, 2, 200, aspect=40))
    fibre = fbm(h, w, 3, 120, aspect=30)
    tone = 0.58 - 0.16 * late - 0.12 * pores + 0.16 * (fibre - 0.5) + 0.18 * (big - 0.5) - 0.05 * board
    dark = np.array([46, 24, 12], np.float32)
    light = np.array([138, 84, 46], np.float32)
    col = dark + (light - dark) * np.clip(tone, 0, 1)[..., None]
    seam = np.exp(-((yy - seam_y) ** 2) / 3.0)
    col *= (1 - 0.6 * seam)[..., None]

    rough = 0.40 + 0.10 * (fbm(h, w, 4, 3) - 0.5) + 0.06 * late
    # chỗ hai cổ tay hay tì ở mép dưới: vecni mòn bóng, gỗ sáng hơn một chút
    rest = np.exp(-(((xcm - 12) / 7.0) ** 2 + ((ycm - 18.5) / 3.0) ** 2))
    rough -= 0.16 * rest
    col *= (1 + 0.06 * rest)[..., None]

    # vết cốc nước: vòng trắng đục, đứt quãng, hơi méo
    cx, cy, rad = 12 + 4.6, 10.6 + 4.4, 3.25
    d = np.sqrt((xcm - cx) ** 2 + ((ycm - cy) * 1.03) ** 2) + (fbm(h, w, 3, 6) - 0.5) * 0.12
    ring = np.exp(-((d - rad) ** 2) / (2 * 0.05 ** 2)) * smoothstep(0.25, 0.6, fbm(h, w, 3, 4))
    inner = np.clip(1 - d / rad, 0, 1) * 0.15 * fbm(h, w, 2, 3)
    haze = np.clip(ring * 0.9 + inner, 0, 1)
    col = col * (1 - haze[..., None] * 0.35) + np.array([176, 150, 122], np.float32) * haze[..., None] * 0.35
    rough += 0.25 * haze

    # xước: nhiều vệt mảnh, phần lớn chạy xiên, vài vệt dài
    sc = lines_mask(h, w, 380, ppc * 0.5, 1, 0.15, 0.6, (40, 120))
    sc = np.maximum(sc, lines_mask(h, w, 18, ppc * 4, 2, -0.2, 0.3, (60, 120)))
    col += sc[..., None] * np.array([70, 52, 36], np.float32) * 0.7
    rough += 0.3 * sc

    # bụi: hạt li ti + xơ vải, dày hơn ở xa chỗ tay tì
    dust = (rng.random((h, w)) > 0.9992).astype(np.float32) * (0.4 + 0.6 * rng.random((h, w)))
    dust = np.maximum(dust, lines_mask(h, w, 50, 10, 1, 0, 3, (70, 150)) * 0.7)
    dust = blur(dust, 0.7) * (1 - 0.8 * rest) * smoothstep(0.3, 0.7, fbm(h, w, 3, 4))
    dust = np.clip(dust * 1.6, 0, 1)
    col = col * (1 - dust[..., None] * 0.55) + np.array([190, 180, 166], np.float32) * dust[..., None] * 0.55
    rough += 0.45 * dust
    save_rgb(col, "desk_albedo.png")
    save_l(np.clip(rough, 0.1, 1), "desk_rough.png")


# ------------------------------------------------------------------ tường
WALL_W, WALL_H = 1000 / 18, 780 / 18


def wall(cm_w=80, cm_h=70, ppc=30):
    w, h = cm_w * ppc, cm_h * ppc
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    # toạ độ tường của cảnh (x từ trái khung, z từ đáy khung)
    xw = xx / ppc - (cm_w / 2 - WALL_W / 2)
    zw = (cm_h / 2 + WALL_H / 2) - yy / ppc

    def px(x, z):
        return (x + cm_w / 2 - WALL_W / 2) * ppc, (cm_h / 2 + WALL_H / 2 - z) * ppc

    n1, n2, n3 = fbm(h, w, 5, 3), fbm(h, w, 4, 20), fbm(h, w, 3, 80)
    base = np.array([204, 180, 146], np.float32)
    shade = 1 + (n1 - 0.5) * 0.16 + (n2 - 0.5) * 0.07 + (n3 - 0.5) * 0.05
    # ngả vàng theo năm: đậm dần lên trên (hơi nóng đèn), loang theo nhiễu
    yellow = np.clip((zw - 10) / 40, 0, 1) * 0.6 + (fbm(h, w, 3, 2) - 0.5) * 0.5
    col = base * shade[..., None] * (1 - np.clip(yellow, 0, 1)[..., None] * np.array([0.03, 0.07, 0.14], np.float32))
    # vệt chảy mờ từ trên xuống
    drip = fbm(h, w, 3, 30, aspect=0.25)
    col *= (1 - 0.025 * smoothstep(0.55, 0.8, drip) * np.clip((zw - 20) / 20, 0, 1))[..., None]

    mark = np.zeros((h, w), np.float32)

    def ghost(x0, z0, x1, z1, rot):
        """Chỗ từng dán giấy rồi gỡ: sơn đỡ ngả màu hơn, góc còn vết keo."""
        m = Image.new("L", (w, h), 0)
        dr = ImageDraw.Draw(m)
        cxp, cyp = px((x0 + x1) / 2, (z0 + z1) / 2)
        hw, hh = (x1 - x0) / 2 * ppc, (z1 - z0) / 2 * ppc
        a = np.radians(rot)
        pts = [(cxp + dx * np.cos(a) - dy * np.sin(a), cyp + dx * np.sin(a) + dy * np.cos(a))
               for dx, dy in ((-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh))]
        dr.polygon(pts, fill=255)
        g = blur(np.asarray(m, np.float32) / 255, 2.5) * (0.4 + 0.25 * n2)
        nonlocal col
        col = col * (1 + g[..., None] * np.array([0.035, 0.06, 0.1], np.float32))
        for k, (dx, dy) in enumerate(((-hw, -hh), (hw, -hh))):
            tx = cxp + dx * np.cos(a) - dy * np.sin(a) + (1 if k else -1) * 6
            ty = cyp + dx * np.sin(a) + dy * np.cos(a) + 4
            t = Image.new("L", (w, h), 0)
            ImageDraw.Draw(t).rectangle([tx - 38, ty - 13, tx + 38, ty + 13], fill=255)
            tm = np.asarray(t.rotate(rot + rng.normal(0, 8), center=(tx, ty)), np.float32) / 255
            tm = blur(tm, 1.5) * smoothstep(0.3, 0.7, fbm(h, w, 3, 30))
            col = col * (1 - tm[..., None] * np.array([0.08, 0.14, 0.26], np.float32))

    ghost(30.0, 6.4, 42.0, 15.2, -2.5)
    ghost(43.5, 3.0, 50.0, 9.0, 3.0)

    # lỗ đinh cũ: chấm tối, viền vữa vỡ sáng hơn
    holes = [(22.3, 40.2), (44.0, 39.6), (33.8, 14.6), (52.1, 15.0), (3.2, 15.5), (27.0, 31.0)]
    hm = Image.new("L", (w, h), 0)
    rm = Image.new("L", (w, h), 0)
    for x, z in holes:
        a, b = px(x, z)
        r = 3 + rng.random() * 2
        ImageDraw.Draw(rm).ellipse([a - r * 2.2, b - r * 2.2, a + r * 2.2, b + r * 2.2], fill=150)
        ImageDraw.Draw(hm).ellipse([a - r, b - r, a + r, b + r], fill=255)
    rim = blur(np.asarray(rm, np.float32) / 255, 1.2) * smoothstep(0.3, 0.6, n3)
    hole = blur(np.asarray(hm, np.float32) / 255, 0.8)
    col = col * (1 + rim[..., None] * 0.12)
    col = col * (1 - hole[..., None] * 0.7)

    # vết bẩn tay và vết quệt sát mặt kệ (chỗ hay rút băng ra)
    smear = np.exp(-(((zw - 5.6) / 1.6) ** 2)) * smoothstep(0.45, 0.75, fbm(h, w, 4, 12, aspect=3))
    smear *= np.clip(1 - np.abs(xw - 14) / 14, 0, 1)
    col = col * (1 - smear[..., None] * np.array([0.10, 0.12, 0.13], np.float32))

    # nứt chân chim từ góc trên phải
    cm = Image.new("L", (w, h), 0)
    dr = ImageDraw.Draw(cm)
    x, y = px(WALL_W + 1, WALL_H - 2)
    ang = np.radians(200)
    pts = [(x, y)]
    for _ in range(70):
        ang += rng.normal(0, 0.35)
        ang = 0.7 * ang + 0.3 * np.radians(205)
        x += np.cos(ang) * 6
        y += np.sin(ang) * 6
        pts.append((x, y))
        if rng.random() < 0.06:
            bx, by, ba = x, y, ang + rng.choice([-0.8, 0.8])
            br = [(bx, by)]
            for _ in range(8):
                ba += rng.normal(0, 0.3)
                bx += np.cos(ba) * 5
                by += np.sin(ba) * 5
                br.append((bx, by))
            dr.line(br, fill=120, width=1)
    dr.line(pts, fill=200, width=1)
    crack = blur(np.asarray(cm, np.float32) / 255, 0.6)
    col = col * (1 - crack[..., None] * 0.45)

    # gạch bút chì: đếm số ngày chờ băng tới (bốn vạch và một vạch chéo, hai nhóm)
    pm = Image.new("L", (w, h), 0)
    dr = ImageDraw.Draw(pm)
    ox, oz = px(46.2, 13.4)
    for g in range(2):
        gx = ox + g * 34
        n = 5 if g == 0 else 3
        for k in range(min(n, 4)):
            x0 = gx + k * 6 + rng.normal(0, 0.8)
            dr.line([x0, oz + rng.normal(0, 1), x0 + rng.normal(1.5, 0.8), oz + 24 + rng.normal(0, 1)], fill=180, width=2)
        if n == 5:
            dr.line([gx - 4, oz + 18, gx + 24, oz + 5], fill=180, width=2)
    pencil = blur(np.asarray(pm, np.float32) / 255, 0.5) * (0.6 + 0.4 * n3)
    col = col * (1 - pencil[..., None] * 0.35)
    save_rgb(col, "wall_albedo.png")


# ------------------------------------------------------------------ vỏ nhựa
def shell(ppc=100):
    w, h = int(10.2 * ppc), int(6.35 * ppc)
    smudge = np.zeros((h, w), np.float32)
    # ngón cái và ngón trỏ cầm hai mép trái phải
    for x, y, a in ((0.05, 0.35, 80), (0.07, 0.72, 100), (0.95, 0.42, -78), (0.9, 0.18, -60),
                    (0.55, 0.88, 10), (0.22, 0.12, 30)):
        s = int(ppc * (1.3 + rng.random() * 0.4))
        stamp(smudge, fingerprint(s, ridge=ppc * 0.045), x * w, y * h, a + rng.normal(0, 10), 0.55 + rng.random() * 0.35)
    oil = smoothstep(0.6, 0.85, fbm(h, w, 4, 3)) * 0.18
    smudge = np.maximum(smudge, oil)
    dust = (rng.random((h, w)) > 0.997).astype(np.float32)
    dust = np.maximum(dust, lines_mask(h, w, 30, 6, 1, 0, 3, (100, 200)))
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    edge = np.minimum.reduce([xx, yy, w - xx, h - yy]) / ppc
    dust = np.maximum(dust, smoothstep(0.15, 0.0, edge) * smoothstep(0.55, 0.8, fbm(h, w, 3, 30)) * 0.5)
    rgb = np.zeros((h, w, 3), np.float32)
    rgb[..., 0] = smudge * 255
    rgb[..., 1] = blur(dust, 0.6) * 255
    save_rgb(rgb, "shell_smudge.png")


# ------------------------------------------------------------------ giấy
def aged_paper(w, h, tone, age=1.0, seed_shift=0, rim_amt=1.0, blotch=1.0):
    """rim_amt: mép ố sẫm (giấy vở, nhãn cũ). Polaroid và giấy note thì 0: mép tối đều quanh tờ
    trông như cái gối nhựa phồng, ngoài đời mép giấy note vẫn sáng và sắc."""
    n1, n2 = fbm(h, w, 5, 3), fbm(h, w, 3, 30)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    edge = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy]) / min(w, h)
    rim = smoothstep(0.08, 0.0, edge + (n2 - 0.5) * 0.03) * rim_amt
    col = np.array(tone, np.float32) * (1 + ((n1 - 0.5) * 0.07 + (n2 - 0.5) * 0.03) * blotch)[..., None]
    yel = np.clip(age * (0.35 + 0.65 * (0.5 + (n1 - 0.5) * blotch)) * 0.5 + rim * age, 0, 1.4)
    col = col * (1 - yel[..., None] * np.array([0.02, 0.06, 0.16], np.float32))
    col = col * (1 - rim[..., None] * 0.08 * age)
    # chấm ố nâu li ti
    fox = (rng.random((h, w)) > 1 - 0.00025 * age).astype(np.float32)
    fox = blur(fox, 1.6) * 6
    col = col * (1 - np.clip(fox, 0, 0.5)[..., None] * np.array([0.1, 0.25, 0.45], np.float32))
    return col


def smudge_on(col, x, y, size, gain, tint=(0.82, 0.8, 0.78)):
    h, w = col.shape[:2]
    m = np.zeros((h, w), np.float32)
    stamp(m, fingerprint(size, ridge=size * 0.035), x * w, y * h, rng.random() * 360, gain)
    return col * (1 - m[..., None] * (1 - np.array(tint, np.float32)))


def polaroids():
    for name, age, prints in (("polaroid_a", 0.8, ((0.08, 0.9), (0.9, 0.12))), ("polaroid_b", 1.2, ((0.85, 0.85),))):
        w, h = 880, 1070
        col = aged_paper(w, h, (240, 236, 224), age * 0.6, rim_amt=0.0, blotch=0.35)
        for x, y in prints:
            col = smudge_on(col, x, y, 260, 0.55)
        # mép dưới cầm nhiều: hơi bẩn
        yy = np.mgrid[0:h, 0:w][0].astype(np.float32)
        dirt = smoothstep(0.82, 1.0, yy / h) * smoothstep(0.5, 0.8, fbm(h, w, 3, 10)) * 0.08
        col *= (1 - dirt[..., None])
        save_rgb(col, f"{name}.png")


def stickies():
    for name, tone in (("sticky_y", (244, 222, 130)), ("sticky_p", (242, 198, 180))):
        w, h = 780, 740
        col = aged_paper(w, h, tone, 0.25, rim_amt=0.0, blotch=0.25)
        # dải keo ở mép trên hơi đậm, bám bụi
        yy = np.mgrid[0:h, 0:w][0].astype(np.float32)
        glue = smoothstep(0.16, 0.10, yy / h)
        col *= (1 - glue[..., None] * 0.05)
        # vết lõm bút từ tờ phía trên (viết đè)
        dents = lines_mask(h, w, 14, 120, 2, 0, 0.08, (30, 60))
        col *= (1 - blur(dents, 0.8)[..., None] * 0.12)
        save_rgb(col, f"{name}.png")


def scrap():
    w, h = 940, 660
    col = aged_paper(w, h, (238, 234, 222), 0.9)
    img = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(img)
    for k in range(9):
        y = 150 + k * 62
        dr.line([0, y, w, y], fill=(150, 170, 196), width=2)
    dr.line([96, 0, 96, h], fill=(214, 140, 140), width=2)
    col = np.asarray(img, np.float32)
    # mép trên xé tay: răng cưa + xơ giấy trắng
    tear = 40 + np.cumsum(rng.normal(0, 2.6, w))
    tear = 34 + (tear - np.linspace(tear[0], tear[-1], w)) * 0.8 + rng.random(w) * 4
    yy = np.mgrid[0:h, 0:w][0].astype(np.float32)
    alpha = (yy > tear[None, :]).astype(np.float32) * 255
    fib = (yy > tear[None, :] - 5) & (yy <= tear[None, :]) & (rng.random((h, w)) > 0.5)
    col = np.where(fib[..., None], np.array([246, 244, 236], np.float32), col)
    alpha = np.where(fib, 200, alpha)
    # lỗ gáy vở bị xé ở mép trái
    for k in range(4):
        cy = 120 + k * 150
        ImageDraw.Draw(m := Image.new("L", (w, h), 0)).ellipse([8, cy - 12, 32, cy + 12], fill=255)
        alpha = np.where(np.asarray(m) > 0, 0, alpha)
    rgba = np.dstack([col, alpha])
    Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA").save(OUT / "scrap.png")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    desk()
    wall()
    shell()
    polaroids()
    stickies()
    scrap()
    print("ok")
