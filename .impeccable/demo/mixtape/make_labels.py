"""Nhãn dán cuộn băng và gáy J-card cho từng màu băng, làm texture cho render_assets.py.

python -I make_labels.py
Ra: tex/label_<i>.png (9 x 4.4 cm), tex/spine_<i>.png (1.3 x 10.2 cm), 150 px/cm.
Chữ tên băng và người gửi không in ở đây: QML viết đè lên để đổi được tiếng Việt / tiếng Anh.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
OUT = HERE / "tex"
PX = 150
# 7 cuộn trên kệ + 5 cuộn trong hộp giày (sampleTapes rồi sampleBox ở MixtapeDemo.qml, trường art)
BANDS = ["#deb06c", "#86a6c8", "#c98a7f", "#9fb98a", "#b49ac9", "#e0a15a", "#d07b6a",
         "#c9b07a", "#c97a6a", "#9a8a72", "#7a9ab0", "#b0907a"]
RUST = (180, 100, 58)
INK = (34, 48, 106)
rng = np.random.default_rng(1997)


def hexrgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


AGES = [0.9, 0.4, 1.0, 0.7, 1.2, 0.5, 0.8, 1.1, 0.9, 1.3, 0.8, 1.0]   # băng nào cũ hơn thì giấy ngả vàng hơn


def big_noise(w, h, cell):
    small = rng.random((h // cell + 2, w // cell + 2)).astype(np.float32)
    return np.asarray(Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255


def age_paper(img, age):
    """Ố vàng loang không đều, chấm ố nâu, mép bẩn tay."""
    w, h = img.size
    a = np.asarray(img, np.float32)
    stain = np.clip(big_noise(w, h, 160) * 0.7 + big_noise(w, h, 60) * 0.3, 0, 1)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    edge = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy]) / (0.12 * min(w, h))
    rim = np.clip(1 - edge, 0, 1) ** 1.5 * (0.6 + 0.4 * big_noise(w, h, 12))
    yel = age * (0.3 + 0.18 * stain) + rim * age * 0.7
    a = a * (1 - yel[..., None] * np.array([0.02, 0.07, 0.17], np.float32))
    a = a * (1 - rim[..., None] * 0.07 * age)
    fox = (rng.random((h, w)) > 1 - 0.0002 * age).astype(np.uint8) * 255
    fox = np.asarray(Image.fromarray(fox).filter(ImageFilter.GaussianBlur(2.2)), np.float32) / 255 * 5
    a = a * (1 - np.clip(fox, 0, 0.45)[..., None] * np.array([0.1, 0.25, 0.45], np.float32))
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")


def fade(c, paper_tone, k):
    return tuple(int(c[j] * (1 - k) + paper_tone[j] * k) for j in range(3))


def paper(w, h, tone=(241, 232, 212)):
    """Giấy ngà: nền hơi loang, xơ giấy mảnh, ố nhẹ ở mép."""
    small = rng.random((h // 24 + 2, w // 24 + 2)).astype(np.float32)
    blot = np.asarray(Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
    fine = rng.normal(0, 1, (h, w)).astype(np.float32)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    edge = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy]) / (0.06 * min(w, h) + 1)
    age = np.clip(1 - edge, 0, 1) ** 2
    base = np.array(tone, np.float32)
    rgb = base * (1 + (blot[..., None] - 0.5) * 0.03 + fine[..., None] * 0.012)
    rgb -= age[..., None] * np.array([18, 24, 34], np.float32)
    img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(img)
    for _ in range(int(w * h / 900)):
        x0, y0 = rng.random() * w, rng.random() * h
        a = rng.random() * np.pi
        ln = 4 + rng.random() * 14
        c = int(200 + rng.random() * 30)
        dr.line([x0, y0, x0 + np.cos(a) * ln, y0 + np.sin(a) * ln], fill=(c, c - 8, c - 22))
    return img.filter(ImageFilter.GaussianBlur(0.5))


def label(i, band):
    w, h = int(9.0 * PX), int(4.4 * PX)
    img = paper(w, h)
    dr = ImageDraw.Draw(img)
    age = AGES[i]
    band = fade(band, (241, 232, 212), 0.12 * age)
    rust = fade(RUST, (241, 232, 212), 0.15 * age)
    serif = ImageFont.truetype(str(HERE / "InstrumentSerif-Regular.ttf"), 84)
    small = ImageFont.truetype(str(HERE / "InstrumentSerif-Regular.ttf"), 54)
    # dòng kẻ cho tên băng và người gửi, phía trên cửa sổ
    for y in (112, 182):
        dr.line([150, y, w - 60, y], fill=(150, 160, 178), width=2)
    # ô chữ A in sẵn
    dr.rectangle([52, 30, 128, 112], outline=INK + (0,), width=4)
    dr.text((90, 72), "A", font=serif, fill=INK, anchor="mm")
    # dải màu ngang qua cửa sổ (tâm cửa sổ ở 0.466 chiều cao nhãn)
    cy = int((1 - 0.466) * h)
    # in lệch nhẹ: dải màu hơi nghiêng, mực không đều
    tilt = 0
    cy += int(rng.normal(0, 3))
    dr.polygon([(0, cy - 46), (w, cy - 46 + tilt), (w, cy - 6 + tilt), (0, cy - 6)], fill=band)
    dr.polygon([(0, cy + 4), (w, cy + 4 + tilt), (w, cy + 18 + tilt), (0, cy + 18)], fill=rust)
    dr.polygon([(0, cy + 26), (w, cy + 26 + tilt), (w, cy + 32 + tilt), (0, cy + 32)], fill=rust)
    dr.text((64, h - 46), "Nutsty", font=small, fill=rust, anchor="lm")
    dr.text((w - 64, h - 46), "C60", font=small, fill=(70, 60, 50), anchor="rm")
    a = np.asarray(img, np.float32)
    ink = 1 + (big_noise(w, h, 6) - 0.5) * 0.08
    img = Image.fromarray(np.clip(a * ink[..., None], 0, 255).astype(np.uint8), "RGB")
    img = age_paper(img, age)
    dr = ImageDraw.Draw(img)
    if i == 3:
        # vết đáy cốc cà phê một nửa ở góc phải
        ring = Image.new("L", (w, h), 0)
        ImageDraw.Draw(ring).ellipse([w - 330, -140, w + 170, 360], outline=255, width=9)
        ring = np.asarray(ring.filter(ImageFilter.GaussianBlur(3)), np.float32) / 255 * (0.4 + 0.6 * big_noise(w, h, 20))
        a = np.asarray(img, np.float32) * (1 - ring[..., None] * np.array([0.12, 0.28, 0.45], np.float32))
        img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")
    if i in (2, 5):
        # nếp gấp chéo: một đường sáng một đường tối sát nhau
        x0 = w * (0.62 if i == 5 else 0.2)
        dr = ImageDraw.Draw(img, "RGBA")
        dr.line([x0, h, x0 + 220, 0], fill=(255, 255, 250, 70), width=3)
        dr.line([x0 + 4, h, x0 + 224, 0], fill=(90, 70, 50, 60), width=2)
    img.save(OUT / f"label_{i}.png")


def spine(i, band):
    w, h = int(1.3 * PX), int(10.2 * PX)
    img = paper(w, h)
    dr = ImageDraw.Draw(img)
    age = AGES[i]
    # gáy quay ra ngoài nên bạc màu vì nắng đèn hơn mặt nhãn
    band = fade(band, (241, 232, 212), 0.25 * age)
    rust = fade(RUST, (241, 232, 212), 0.3 * age)
    dr.rectangle([0, 0, w, int(h * 0.13)], fill=band)
    y = int(h * 0.13)
    dr.rectangle([0, y + 8, w, y + 18], fill=rust)
    dr.rectangle([0, y + 26, w, y + 30], fill=rust)
    img = age_paper(img, age * 1.2)
    if i == 4:
        # mẩu băng keo dán lại chỗ gáy rách
        dr = ImageDraw.Draw(img, "RGBA")
        dr.rectangle([0, int(h * 0.62), w, int(h * 0.62) + 70], fill=(236, 214, 150, 90))
    img.save(OUT / f"spine_{i}.png")


# mặt trong J-card khi mở phẳng: [mặt bìa 6.5 | gáy 1.3 | vạt 1.6] x 10.2 cm.
# Số đo khớp với JC_* trong render_assets.py và khối chữ trên J-card ở MixtapeDemo.qml.
JC_FRONT, JC_SPINE, JC_FLAP, JC_H = 6.5, 1.3, 1.6, 10.2
JC_HEAD, JC_ROW0, JC_PITCH, JC_ROWS = 1.5, 2.4, 0.55, 14


def jcard(i, band):
    w, h = int((JC_FRONT + JC_SPINE + JC_FLAP) * PX), int(JC_H * PX)
    img = paper(w, h)
    dr = ImageDraw.Draw(img)
    age = AGES[i]
    band = fade(band, (241, 232, 212), 0.12 * age)
    rust = fade(RUST, (241, 232, 212), 0.15 * age)
    serif = ImageFont.truetype(str(HERE / "InstrumentSerif-Regular.ttf"), 84)
    fw = int(JC_FRONT * PX)
    # dải màu đầu trang như nhãn băng, ô chữ A in sẵn
    hb = int(JC_HEAD * PX)
    dr.rectangle([0, 0, fw, hb - 34], fill=band)
    dr.rectangle([0, hb - 24, fw, hb - 12], fill=rust)
    dr.rectangle([0, hb - 6, fw, hb - 2], fill=rust)
    dr.rectangle([40, 26, 116, 102], outline=INK, width=4)
    dr.text((78, 66), "A", font=serif, fill=INK, anchor="mm")
    # dòng kẻ in mờ cho danh sách bài
    for r in range(JC_ROWS):
        y = int((JC_ROW0 + JC_PITCH * r) * PX)
        dr.line([60, y, fw - 50, y], fill=(158, 168, 186), width=2)
    # vạt gấp: ô B và vài dòng trống
    fx = fw + int(JC_SPINE * PX)
    dr.rectangle([fx, 0, w, hb - 34], fill=band)
    dr.rectangle([fx + 30, 26, fx + 106, 102], outline=INK, width=4)
    dr.text((fx + 68, 66), "B", font=serif, fill=INK, anchor="mm")
    for r in range(JC_ROWS):
        y = int((JC_ROW0 + JC_PITCH * r) * PX)
        dr.line([fx + 24, y, w - 24, y], fill=(158, 168, 186), width=2)
    img = age_paper(img, age)
    # vết nếp gấp: mép sáng mép tối ở hai đường gấp
    dr = ImageDraw.Draw(img, "RGBA")
    for x in (fw, fx):
        dr.line([x - 2, 0, x - 2, h], fill=(255, 252, 244, 70), width=3)
        dr.line([x + 1, 0, x + 1, h], fill=(90, 70, 50, 55), width=2)
    img.save(OUT / f"jcard_{i}.png")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for i, b in enumerate(BANDS):
        label(i, hexrgb(b))
        spine(i, hexrgb(b))
        jcard(i, hexrgb(b))
    print("ok", len(BANDS))
