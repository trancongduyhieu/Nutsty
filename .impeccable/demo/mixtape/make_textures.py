"""Sinh texture cho demo băng mixtape (chạy lại được, seed cố định).

python .impeccable/demo/mixtape/make_textures.py
Ra: desk.png, shell_wear.png, paper_grain.png, tape.png, tape_b.png
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent
rng = np.random.default_rng(1997)


def fbm(h, w, octaves=5, base=4):
    """Nhiễu fractal 0..1 bằng cách phóng to lưới ngẫu nhiên."""
    acc = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        gh, gw = base * 2**o + 1, base * 2**o + 1
        g = rng.random((gh, int(gw * w / h) + 2)).astype(np.float32)
        img = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        acc += amp * (np.asarray(img, np.float32) / 255.0)
        total += amp
        amp *= 0.5
    return acc / total


def save_rgba(arr, name):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA").save(OUT / name)


# ---- 1. mặt bàn gỗ dưới đèn bàn: ván ghép, vân dọc theo chiều dài ván ----
def streaks(h, w, sx, sy):
    g = rng.random((max(2, h // sy), max(2, w // sx))).astype(np.float32)
    img = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(img, np.float32) / 255


def desk(w=1000, h=780):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    plank_h = 260
    seam_off = (yy // plank_h)
    local = yy - seam_off * plank_h
    warp = fbm(h, w, 4, 2) * 30
    rings = np.sin((local + warp + np.sin(xx * 0.004 + seam_off * 2.1) * 26) * 0.16 + seam_off * 3)
    t = (0.5 + 0.10 * rings
         + 0.22 * (streaks(h, w, 60, 2) - 0.5)
         + 0.14 * (streaks(h, w, 14, 1) - 0.5)
         + 0.08 * (fbm(h, w, 3, 4) - 0.5)
         + (seam_off % 2) * 0.05)
    dark = np.array([40, 24, 14], np.float32)
    light = np.array([128, 82, 46], np.float32)
    col = dark + (light - dark) * np.clip(t, 0, 1)[..., None]
    seam = np.exp(-((local - 0.5) ** 2) / 2.0) + np.exp(-((local - plank_h + 0.5) ** 2) / 2.0)
    col *= (1 - 0.55 * seam)[..., None]
    lx, ly = w * 0.34, -h * 0.1
    d = np.sqrt((xx - lx) ** 2 + ((yy - ly) * 1.1) ** 2) / w
    lamp = np.clip(1.36 - d * 0.92, 0.2, 1.3) ** 1.6
    col = col * lamp[..., None] * np.array([1.16, 1.0, 0.78], np.float32)
    over = Image.new("L", (w, h), 0)
    dr = ImageDraw.Draw(over)
    for _ in range(60):
        x0, y0 = rng.random() * w, rng.random() * h
        ln = 20 + rng.random() * 120
        a = rng.normal(0.0, 0.5)
        dr.line([x0, y0, x0 + np.cos(a) * ln, y0 + np.sin(a) * ln], fill=int(14 + rng.random() * 22), width=1)
    over = np.asarray(over.filter(ImageFilter.GaussianBlur(0.5)), np.float32)
    col += over[..., None] * np.array([1.0, 0.85, 0.65]) * lamp[..., None]
    vig = np.clip(1.0 - (((xx - w / 2) / (w * 0.7)) ** 2 + ((yy - h * 0.42) / (h * 0.78)) ** 2) * 0.5, 0.42, 1.0)
    col *= vig[..., None]
    Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").save(OUT / "desk.png")


# ---- 2. trầy xước và bụi trên vỏ nhựa (lớp trong suốt phủ lên) ----
def shell_wear(w=560, h=352):
    a = Image.new("L", (w * 2, h * 2), 0)
    dr = ImageDraw.Draw(a)
    W, H = w * 2, h * 2
    # xước mảnh: phần lớn ngắn, theo vài hướng chính (cọ vào túi, vào bàn)
    for _ in range(200):
        x0, y0 = rng.random() * W, rng.random() * H
        ln = rng.exponential(26) + 4
        ang = rng.choice([0.25, -0.4, 1.2]) + rng.normal(0, 0.18)
        dr.line([x0, y0, x0 + np.cos(ang) * ln, y0 + np.sin(ang) * ln],
                fill=int(40 + rng.random() * 90), width=1)
    # vài vết xước dài cong
    for _ in range(7):
        x0, y0 = rng.random() * W, rng.random() * H
        pts = [(x0, y0)]
        ang = rng.normal(0.3, 0.5)
        for _ in range(12):
            ang += rng.normal(0, 0.06)
            x0 += np.cos(ang) * 18
            y0 += np.sin(ang) * 18
            pts.append((x0, y0))
        dr.line(pts, fill=int(70 + rng.random() * 60), width=1)
    # mòn ở bốn góc và mép
    m = np.zeros((H, W), np.float32)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    edge = np.minimum(np.minimum(xx, W - xx), np.minimum(yy, H - yy))
    m += np.clip(1 - edge / 26, 0, 1) * fbm(H, W, 5, 10) * 120
    arr = np.maximum(np.asarray(a, np.float32), m)
    # bụi
    dust = (rng.random((H, W)) > 0.9986).astype(np.float32) * 160
    arr = np.maximum(arr, dust)
    alpha = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).resize((w, h), Image.LANCZOS)
    rgba = np.zeros((h, w, 4), np.float32)
    rgba[..., :3] = 235
    rgba[..., 3] = np.asarray(alpha, np.float32) * 0.85
    save_rgba(rgba, "shell_wear.png")


# ---- 3. thớ giấy, lặp được ----
def paper_grain(n=256):
    f = fbm(n, n, 6, 8)
    fib = np.zeros((n, n), np.float32)
    img = Image.new("L", (n, n), 0)
    dr = ImageDraw.Draw(img)
    for _ in range(260):
        x0, y0 = rng.random() * n, rng.random() * n
        ang = rng.random() * np.pi
        ln = 3 + rng.random() * 12
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                dr.line([x0 + ox, y0 + oy, x0 + ox + np.cos(ang) * ln, y0 + oy + np.sin(ang) * ln],
                        fill=int(60 + rng.random() * 80))
    fib = np.asarray(img.filter(ImageFilter.GaussianBlur(0.4)), np.float32)
    rgba = np.zeros((n, n, 4), np.float32)
    rgba[..., 0], rgba[..., 1], rgba[..., 2] = 92, 70, 44
    rgba[..., 3] = np.clip((f - 0.5) * 90 + 26 + fib * 0.25, 0, 255)
    save_rgba(rgba, "paper_grain.png")


# ---- 4. băng keo giấy: trong mờ, hai đầu xé răng cưa có xơ ----
def tape(name, w=190, h=54, tint=(232, 214, 160)):
    W, H = w * 2, h * 2
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    jag_l = 10 + np.cumsum(rng.normal(0, 2.2, H)); jag_l = 14 + (jag_l - jag_l.mean()) * 0.6
    jag_r = np.cumsum(rng.normal(0, 2.2, H)); jag_r = W - 14 + (jag_r - jag_r.mean()) * 0.6
    jag_l += rng.random(H) * 5; jag_r -= rng.random(H) * 5
    inside = (xx > jag_l[:, None]) & (xx < jag_r[:, None])
    # xơ giấy mảnh lòi ra ở đầu xé
    fringe = ((xx > jag_l[:, None] - 6) & (xx <= jag_l[:, None]) | (xx >= jag_r[:, None]) & (xx < jag_r[:, None] + 6))
    fringe &= rng.random((H, W)) > 0.55
    grain = fbm(H, W, 5, 6)
    a = np.where(inside, 170 + (grain - 0.5) * 70, 0) + np.where(fringe, 70, 0)
    # mép dọc dày hơn một chút
    edgeY = np.minimum(yy, H - yy)
    a = np.where(inside & (edgeY < 3), a + 25, a)
    rgba = np.zeros((H, W, 4), np.float32)
    shade = 1.0 + (grain[..., None] - 0.5) * 0.18
    rgba[..., :3] = np.array(tint, np.float32) * shade
    rgba[..., 3] = np.clip(a, 0, 255)
    img = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA").resize((w, h), Image.LANCZOS)
    img.save(OUT / name)


# ---- 5. tường vữa dưới đèn bàn ----
def wall(w=1000, h=780):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = fbm(h, w, 6, 6)
    fine = fbm(h, w, 3, 60)
    base = np.array([112, 92, 72], np.float32)
    col = base * (0.9 + (n - 0.5) * 0.22 + (fine - 0.5) * 0.12)[..., None]
    lx, ly = w * 0.3, -h * 0.05
    d = np.sqrt((xx - lx) ** 2 + ((yy - ly) * 1.2) ** 2) / w
    lamp = np.clip(1.35 - d * 1.0, 0.25, 1.3) ** 1.5
    col = col * lamp[..., None] * np.array([1.14, 1.0, 0.8], np.float32)
    vig = np.clip(1.0 - (((xx - w * 0.45) / (w * 0.75)) ** 2 + ((yy - h * 0.4) / (h * 0.85)) ** 2) * 0.45, 0.45, 1.0)
    col *= vig[..., None]
    Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").save(OUT / "wall.png")


# ---- 6. bìa nhạc mẫu (thay cho ảnh bìa thật lấy từ playback_events) ----
COVERS = [
    ("cover_1", (36, 52, 92), (224, 132, 84), "sun"),
    ("cover_2", (22, 60, 54), (196, 210, 150), "waves"),
    ("cover_3", (120, 40, 52), (240, 196, 120), "rings"),
    ("cover_4", (30, 28, 40), (150, 120, 220), "bars"),
    ("cover_5", (214, 186, 140), (60, 48, 40), "sun"),
    ("cover_6", (40, 80, 120), (250, 230, 200), "rings"),
    ("album", (60, 36, 28), (236, 170, 90), "waves"),
]


def cover(name, c0, c1, motif, n=320):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n
    g = np.clip(yy * 0.9 + xx * 0.2, 0, 1)[..., None]
    arr = np.array(c0, np.float32) * (1 - g) + np.array(c0, np.float32) * 0.55 * g
    img = Image.fromarray(arr.astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(img)
    if motif == "sun":
        dr.ellipse([n * 0.28, n * 0.22, n * 0.72, n * 0.66], fill=c1)
        for i in range(6):
            y = n * (0.58 + i * 0.06)
            dr.rectangle([0, y, n, y + n * 0.025], fill=c0)
    elif motif == "waves":
        for i in range(9):
            pts = [(x, n * (0.3 + i * 0.07) + np.sin(x / n * 6.3 + i) * n * 0.03) for x in range(0, n + 8, 8)]
            dr.line(pts, fill=c1, width=max(2, int(n * 0.012)))
    elif motif == "rings":
        for i in range(7, 0, -1):
            r = n * 0.06 * i
            dr.ellipse([n / 2 - r, n * 0.55 - r, n / 2 + r, n * 0.55 + r], outline=c1, width=max(2, int(n * 0.01)))
    else:
        for i in range(12):
            hgt = n * (0.15 + 0.5 * abs(np.sin(i * 1.7)))
            x = n * (0.12 + i * 0.065)
            dr.rectangle([x, n * 0.8 - hgt, x + n * 0.04, n * 0.8], fill=c1)
    a = np.asarray(img, np.float32)
    a += (rng.random((n, n, 1)) - 0.5) * 18
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB").save(OUT / f"{name}.png")


def artist_photo(w=260, h=320):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = (yy / h)[..., None]
    arr = np.array([70, 60, 96], np.float32) * (1 - t) + np.array([226, 150, 100], np.float32) * t
    img = Image.fromarray(arr.astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(img)
    dr.ellipse([w * 0.34, h * 0.26, w * 0.66, h * 0.52], fill=(24, 18, 20))
    dr.ellipse([w * 0.12, h * 0.56, w * 0.88, h * 1.25], fill=(24, 18, 20))
    dr.rectangle([w * 0.45, h * 0.48, w * 0.55, h * 0.6], fill=(24, 18, 20))
    img = img.filter(ImageFilter.GaussianBlur(1.2))
    a = np.asarray(img, np.float32) + (rng.random((h, w, 1)) - 0.5) * 22
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB").save(OUT / "artist.png")


if __name__ == "__main__":
    desk()
    shell_wear()
    paper_grain()
    tape("tape.png")
    tape("tape_b.png", 150, 50, (226, 200, 150))
    wall()
    for c in COVERS:
        cover(*c)
    artist_photo()
    print("ok")
