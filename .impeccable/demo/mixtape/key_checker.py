"""Bỏ nền caro giả mà ChatGPT vẽ thẳng vào ảnh khi được bảo "nền trong suốt" (ảnh ra RGB, không có alpha).

Caro là hai mức xám trung tính; nhân vật thì ấm (kem, nâu, vàng) và có viền nét kín, nên lấp từ mép ảnh qua
những điểm xám trung tính sẽ dừng ở viền, không ăn vào bóng xám trên tất.

python -I key_checker.py <ảnh vào> <ảnh ra.png>
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def main():
    im = Image.open(sys.argv[1]).convert("RGB")
    a = np.asarray(im).astype(np.int16)
    sat = a.max(-1) - a.min(-1)
    lum = a.mean(-1)
    # hai mức xám của caro đo ở mép ảnh
    edge = np.concatenate([lum[0], lum[-1], lum[:, 0], lum[:, -1]])
    lo, hi = np.percentile(edge, 25), np.percentile(edge, 75)
    # cả dải xám giữa hai mức: viền ô caro bị khử răng cưa thành xám trung gian, thiếu nó các ô rời nhau
    cand = (sat < 10) & (lum > lo - 16) & (lum < hi + 16)
    # lấp từ mép: chỉ phần nền nối liền ra ngoài
    m = Image.fromarray(np.where(cand, 128, 0).astype(np.uint8))
    w, h = m.size
    for x in range(0, w, 7):
        for y in (0, h - 1):
            if m.getpixel((x, y)) == 128:
                ImageDraw.floodfill(m, (x, y), 255)
    for y in range(0, h, 7):
        for x in (0, w - 1):
            if m.getpixel((x, y)) == 128:
                ImageDraw.floodfill(m, (x, y), 255)
    bg = np.asarray(m) == 255
    # mép caro lẫn với nét khử răng cưa: nới nền 1px rồi làm mềm alpha
    bgi = Image.fromarray((bg * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3))
    alpha = Image.fromarray(255 - np.asarray(bgi)).filter(ImageFilter.GaussianBlur(0.8))
    out = im.convert("RGBA")
    out.putalpha(alpha)
    out = out.crop(out.getbbox())
    out.save(sys.argv[2])
    print(out.size)


if __name__ == "__main__":
    main()
