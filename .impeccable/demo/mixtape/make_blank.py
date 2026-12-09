"""Băng trắng và bìa J-card trắng cho bàn thu băng (phía người gửi), làm texture cho render_assets.py.

Bìa chép 1:1 bố cục bìa trắng TDK D60 thật (ảnh chụp bìa mở phẳng, mặt trong): nắp trên có ô A/B,
ngày giờ, mono/stereo, khử nhiễu; dải gáy có chữ dòng băng và logo hãng trên dải đen nghiêng (in
ngược); 11 dòng kẻ chấm, hàng chấm giữa chia mặt A trái / B phải; dải dưới có A, B tròn đen in ngược.
Logo TDK thay bằng hãng của mình, Nutsty; chữ "D" thay bằng "C60".

python -I make_blank.py
Ra: tex/label_12.png (nhãn băng trắng mới), tex/jcard_blank_vi.png, tex/jcard_blank_en.png
"""
import json

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from make_labels import HERE, OUT, PX, RUST, INK, hexrgb, fade, paper, age_paper, big_noise

BLANK = 12                 # chỉ số ảnh của băng trắng (sau 12 cuộn 0..11 của make_labels.py)
BAND = hexrgb("#deb06c")
# số đo bìa thật (cm), đo trên ảnh chụp bìa mở phẳng 10.2 cm ngang
JW, JH = 10.2, 8.7
HEAD, SPINE_B, LINES_B = 1.04, 2.27, 7.69     # đáy nắp, đáy dải gáy, đáy vùng kẻ dòng
ROWS = 11
B_DX = 5.05                                    # khối B dời sang phải so với khối A
MID_X = 5.16                                   # hàng chấm giữa

PRINT = (28, 28, 30)
RULE = (150, 150, 152)
WORDS = {
    "vi": {"date": "NGÀY", "time": "GIỜ", "mono": "ÂM ĐƠN", "stereo": "ÂM NỔI", "nr": "GIẢM ỒN",
           "on": "BẬT", "off": "TẮT", "nrfull": "GIẢM ỒN", "dt": "NGÀY/GIỜ"},
    "en": {"date": "DATE", "time": "TIME", "mono": "MONO", "stereo": "STEREO", "nr": "N.R.",
           "on": "ON", "off": "OFF", "nrfull": "NOISE REDUCTION", "dt": "DATE/TIME"},
}


def font(name, size):
    return ImageFont.truetype(str(HERE / name), size)


def text(img, xy, s, f, fill=PRINT, squeeze=0.86, anchor="lm", flip=False):
    """Chữ in khổ hẹp như chữ trên bìa thật; flip: in ngược 180 độ."""
    l, t, r, b = f.getbbox(s, anchor="ls")
    w, h = r - l + 8, b - t + 8
    tile = Image.new("L", (w, h), 0)
    ImageDraw.Draw(tile).text((4 - l, 4 - t), s, font=f, fill=255, anchor="ls")
    tile = tile.resize((max(1, round(w * squeeze)), h), Image.LANCZOS)
    if flip:
        tile = tile.rotate(180)
    x, y = xy
    tw, th = tile.size
    x = x - tw if anchor[0] == "r" else x - tw / 2 if anchor[0] == "m" else x
    y = y - th / 2
    img.paste(Image.new("RGB", tile.size, fill), (round(x), round(y)), tile)


def cm(v):
    return round(v * PX)


def checkbox(dr, x, y, s=cm(0.11)):
    dr.rectangle([x, y - s // 2, x + s, y + s // 2], outline=PRINT, width=2)


def side_block(img, dr, x0, letter, w, big, small):
    sq = 0.74 if w is WORDS["vi"] else 0.86   # chữ Việt dài hơn: in hẹp hơn cho vừa khổ bìa như bản thật
    """Khối A hoặc B trên nắp: chữ cái to, NGÀY/GIỜ với chấm ngăn, ô mono/stereo, khử nhiễu."""
    dr.text((cm(x0 + 0.34), cm(0.55)), letter, font=big, fill=PRINT, anchor="lm")
    text(img, (cm(x0 + 0.81), cm(0.38)), w["date"], small, squeeze=sq)
    text(img, (cm(x0 + 0.81), cm(0.66)), w["time"], small, squeeze=sq)
    for xx in (1.86, 2.3):
        dr.ellipse([cm(x0 + xx) - 3, cm(0.38) - 3, cm(x0 + xx) + 3, cm(0.38) + 3], fill=PRINT)
    dr.ellipse([cm(x0 + 2.05) - 3, cm(0.66) - 3, cm(x0 + 2.05) + 3, cm(0.66) + 3], fill=PRINT)
    def wcm(t):
        return small.getlength(t) * sq / PX
    checkbox(dr, cm(x0 + 2.82), cm(0.4))
    text(img, (cm(x0 + 2.97), cm(0.4)), w["mono"], small, squeeze=sq)
    checkbox(dr, cm(x0 + 2.82), cm(0.69))
    text(img, (cm(x0 + 2.97), cm(0.69)), w["stereo"], small, squeeze=sq)
    # hàng trên chảy theo bề rộng chữ: bản tiếng Việt chữ dài hơn, giữ khoảng cách như bản in thật
    x = max(x0 + 3.62, x0 + 2.97 + wcm(w["mono"]) + 0.12)
    text(img, (cm(x), cm(0.4)), w["nr"], small, squeeze=sq)
    x = max(x0 + 4.16, x + wcm(w["nr"]) + 0.12)
    for k in ("on", "off"):
        checkbox(dr, cm(x), cm(0.4))
        text(img, (cm(x + 0.15), cm(0.4)), w[k], small, squeeze=sq)
        x += 0.15 + wcm(w[k]) + 0.12
    # ngoặc ghi tên chuẩn khử nhiễu
    text(img, (cm(x0 + 3.72), cm(0.69)), "[", small, squeeze=1)
    text(img, (cm(x0 + 4.98), cm(0.69)), "]", small, squeeze=1, anchor="rm")


def perforation(dr, y, w):
    """Nếp gấp dập sẵn: vạch đứt ngắn, hơi lượn như vết dao dập trên bìa thật."""
    x = 0
    while x < w:
        dy = 2 * np.sin(x / 23)
        dr.line([x, y + dy, x + 9, y + dy], fill=(205, 203, 196), width=2)
        x += 15


def jcard(lang):
    w, h = cm(JW), cm(JH)
    img = Image.blend(paper(w, h, tone=(246, 244, 238)), Image.new("RGB", (w, h), (244, 242, 236)), 0.65)
    dr = ImageDraw.Draw(img)
    wd = WORDS[lang]
    big = font("Inter-Bold.ttf", cm(0.5))
    small = font("Inter-Medium.ttf", cm(0.15))
    # nắp trên
    side_block(img, dr, 0.0, "A", wd, big, small)
    side_block(img, dr, B_DX, "B", wd, big, small)
    perforation(dr, cm(HEAD), w)
    # dải gáy: chữ dòng băng to nét viền nghiêng (bìa thật in ngược để đọc xuôi khi gấp; ở đây bìa mở phẳng nên in xuôi) bên trái, logo hãng trên dải đen nghiêng bên phải
    serif = ImageFont.truetype(str(HERE / "InstrumentSerif-Regular.ttf"), cm(0.78))
    tile = Image.new("L", (cm(1.6), cm(1.0)), 0)
    td = ImageDraw.Draw(tile)
    td.text((cm(0.8), cm(0.5)), "C60", font=serif, fill=255, anchor="mm", stroke_width=3, stroke_fill=255)
    td.text((cm(0.8), cm(0.5)), "C60", font=serif, fill=0, anchor="mm")
    tile = tile.transform(tile.size, Image.AFFINE, (1, 0.22, -cm(0.1), 0, 1, 0), Image.BICUBIC)
    img.paste(Image.new("RGB", tile.size, PRINT), (cm(0.5), cm(1.22)), tile)
    y0, y1 = cm(1.82), cm(SPINE_B) + 2
    dr.polygon([(cm(7.88), y1), (cm(8.18), y0), (w, y0), (w, y1)], fill=PRINT)
    text(img, (cm(9.0), (y0 + y1) / 2), "Nutsty", ImageFont.truetype(str(HERE / "InstrumentSerif-Regular.ttf"), cm(0.36)),
         fill=(246, 244, 238), squeeze=1.0, anchor="mm")
    perforation(dr, cm(SPINE_B), w)
    # vùng kẻ dòng: 11 hàng, đường chấm mảnh, chấm giữa mỗi hàng
    pitch = (LINES_B - SPINE_B) / ROWS
    for r in range(1, ROWS):
        y = cm(SPINE_B + pitch * r)
        for x in range(cm(0.17), cm(10.03), 7):
            dr.line([x, y, x + 3, y], fill=RULE, width=1)
    for r in range(ROWS):
        y = cm(SPINE_B + pitch * (r + 0.5))
        dr.ellipse([cm(MID_X) - 4, y - 4, cm(MID_X) + 4, y + 4], fill=PRINT)
    dr.line([0, cm(LINES_B), w, cm(LINES_B)], fill=PRINT, width=4)
    # dải dưới (in xuôi, cùng chiều bìa mở phẳng): A, B tròn đen + KHỬ NHIỄU, NGÀY/GIỜ
    tiny = font("Inter-Medium.ttf", cm(0.14))
    yc = cm(8.26)
    for cx, letter in ((JW - 9.58, "A"), (JW - 4.57, "B")):   # vị trí bản thật lật 180 độ
        r = cm(0.25)
        dr.ellipse([cm(cx) - r, yc - r, cm(cx) + r, yc + r], fill=PRINT)
        text(img, (cm(cx), yc), letter, font("Inter-Bold.ttf", cm(0.32)), fill=(246, 244, 238), squeeze=1, anchor="mm")
        text(img, (cm(cx) + r + cm(0.12), yc - cm(0.1)), wd["nrfull"], tiny, anchor="lm")
        text(img, (cm(cx) + r + cm(0.12), yc + cm(0.12)), wd["dt"], tiny, anchor="lm")
    a = np.asarray(img, np.float32)
    ink = 1 + (big_noise(w, h, 6) - 0.5) * 0.05
    img = Image.fromarray(np.clip(a * ink[..., None], 0, 255).astype(np.uint8), "RGB")
    img = age_paper(img, 0.12)
    img.save(OUT / f"jcard_blank_{lang}.png")


def label():
    """Nhãn băng trắng mới: cùng mẫu nhãn các cuộn khác (dải màu, ô A, C60), thêm tên hãng, chưa ố."""
    w, h = int(9.0 * PX), int(4.4 * PX)
    img = paper(w, h)
    dr = ImageDraw.Draw(img)
    serif = ImageFont.truetype(str(HERE / "InstrumentSerif-Regular.ttf"), 84)
    small = ImageFont.truetype(str(HERE / "InstrumentSerif-Regular.ttf"), 54)
    for y in (112, 182):
        dr.line([150, y, w - 60, y], fill=(150, 160, 178), width=2)
    dr.rectangle([52, 30, 128, 112], outline=INK, width=4)
    dr.text((90, 72), "A", font=serif, fill=INK, anchor="mm")
    cy = int((1 - 0.466) * h)
    dr.rectangle([0, cy - 46, w, cy - 6], fill=BAND)
    dr.rectangle([0, cy + 4, w, cy + 18], fill=RUST)
    dr.rectangle([0, cy + 26, w, cy + 32], fill=RUST)
    dr.text((64, h - 46), "Nutsty", font=small, fill=fade(RUST, (241, 232, 212), 0.1), anchor="lm")
    dr.text((w - 64, h - 46), "C60", font=small, fill=(70, 60, 50), anchor="rm")
    img = age_paper(img, 0.08)
    img.save(OUT / f"label_{BLANK}.png")


def tl027_label():
    """Tem nhãn giấy trắng dán trên thân bút bi quốc dân: giữ đúng bố cục quen thuộc
    ('Bút bi - 0.5 mm  MỰC XANH' + mã vạch giả lập), nhưng che mờ kiểu mosaic meme ngay vùng logo/mã hiệu
    để ai nhìn cũng nhận ra mà không dính bản quyền thương hiệu."""
    w, h = 1080, 220
    img = Image.new("RGB", (w, h), (250, 250, 248))
    dr = ImageDraw.Draw(img)
    ink = (14, 16, 20)
    dr.rectangle([1, 1, w - 2, h - 2], outline=(230, 230, 226), width=2)

    # Vẽ bóng dáng logo + mã hiệu bên trái rồi che mờ dạng mosaic censor kiểu meme TV
    dr.polygon([(44, 48), (146, 48), (138, 76), (104, 76), (86, 174), (56, 174), (74, 76), (38, 76)], fill=ink)
    dr.polygon([(128, 78), (158, 78), (144, 146), (186, 146), (180, 174), (112, 174)], fill=ink)
    dr.polygon([(152, 48), (190, 48), (186, 66), (148, 66)], fill=ink)

    f_code = font("Inter-Bold.ttf", 28)
    f_info = font("Inter-Bold.ttf", 26)
    f_num = font("Inter-Medium.ttf", 24)
    dr.text((208, 148), "TL-027", font=f_code, fill=ink)

    # Che mờ mosaic ô vuông rõ khối đúng vùng logo & mã hiệu (x=24..326, y=22..198):
    # cỡ ô 32px để khi thu nhỏ lên thân bút trên màn hình vẫn nhận rõ ô vuông censor kiểu meme TV
    cbox = (24, 22, 326, 198)
    patch = img.crop(cbox).filter(ImageFilter.GaussianBlur(radius=2))
    pw, ph = patch.size
    cell = 32
    mosaic = patch.resize((max(1, pw // cell), max(1, ph // cell)), Image.BOX).resize((pw, ph), Image.NEAREST)
    img.paste(mosaic, cbox[:2])

    # Phần mô tả chung & mã vạch hư cấu giữ sắc nét để tương phản vui mắt với ô che mờ
    dr.text((342, 20), "Bút bi - 0.5 mm   MỰC XANH", font=f_info, fill=ink)

    L_ENC = ["0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111", "0111011", "0110111", "0001011"]
    G_ENC = ["0100111", "0110011", "0011011", "0100001", "0011101", "0111001", "0000101", "0010001", "0001001", "0010111"]
    R_ENC = ["1110010", "1100110", "1101100", "1000010", "1011100", "1001110", "1010000", "1000100", "1001000", "1110100"]
    # Mã EAN-13 hư cấu (không dùng tiền tố GS1 doanh nghiệp thật), tự tính số kiểm tra
    base12 = "000000000027"
    chk = (10 - sum(int(c) * (3 if i % 2 else 1) for i, c in enumerate(base12)) % 10) % 10
    digits = base12 + str(chk)
    par = "LLLLLL"
    bits = "101"
    for idx, ch in enumerate(digits[1:7]):
        bits += (L_ENC if par[idx] == "L" else G_ENC)[int(ch)]
    bits += "01010"
    for ch in digits[7:]:
        bits += R_ENC[int(ch)]
    bits += "101"

    bar_x0 = 376
    mod_w = 7
    for i, bit in enumerate(bits):
        if bit == "1":
            tall = i < 3 or (45 <= i < 50) or i >= 92
            y1 = 186 if tall else 170
            x = bar_x0 + i * mod_w
            dr.rectangle([x, 60, x + mod_w - 2, y1], fill=ink)

    dr.text((352, 178), digits[0], font=f_num, fill=ink)
    dr.text((414, 178), " ".join(digits[1:7]), font=f_num, fill=ink)
    dr.text((734, 178), " ".join(digits[7:]), font=f_num, fill=ink)

    img.save(OUT / "tl027_label.png")


if __name__ == "__main__":
    label()
    for lang in WORDS:
        jcard(lang)
    tl027_label()
    print(json.dumps({"jcard": [JW, JH], "head": HEAD, "spine": SPINE_B, "lines": LINES_B, "rows": ROWS, "mid": MID_X}))
